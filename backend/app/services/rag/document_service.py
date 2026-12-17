"""PDF validation, text extraction, chunking, and document management service."""

import uuid
from pathlib import Path
from typing import List, Optional

from pypdf import PdfReader
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.exceptions import EntityNotFoundError, ForbiddenError, ValidationAppError
from app.models.document import Document, DocumentChunk
from app.services.rag.embedding_service import EmbeddingService

ALLOWED_PDF_MIME_TYPES = {"application/pdf", "application/x-pdf", "application/octet-stream"}


def chunk_text(text: str, chunk_size: int = 550, overlap: int = 100) -> List[str]:
    """Split text into overlapping character chunks aligned to whitespace where possible."""
    cleaned = " ".join(text.split())
    if not cleaned:
        return []
    if len(cleaned) <= chunk_size:
        return [cleaned]

    chunks: List[str] = []
    start = 0
    while start < len(cleaned):
        end = min(len(cleaned), start + chunk_size)
        if end < len(cleaned):
            space_pos = cleaned.rfind(" ", start + chunk_size // 2, end)
            if space_pos > start:
                end = space_pos
        piece = cleaned[start:end].strip()
        if piece:
            chunks.append(piece)
        if end >= len(cleaned):
            break
        start = max(end - overlap, start + 1)
    return chunks


class DocumentService:
    """Handles PDF ingestion, validation, chunking, embedding, and deletion."""

    def __init__(self, db: Session) -> None:
        self.db = db
        self.settings = get_settings()
        self.embedder = EmbeddingService()

    async def upload_pdf(
        self,
        user_id: int,
        original_filename: str,
        content_type: Optional[str],
        file_bytes: bytes,
        topic_id: Optional[int] = None,
    ) -> Document:
        if not original_filename.lower().endswith(".pdf"):
            raise ValidationAppError("Only PDF (.pdf) files are supported.")

        if content_type and content_type.lower() not in ALLOWED_PDF_MIME_TYPES:
            raise ValidationAppError(f"Unsupported content type '{content_type}'. Upload a valid PDF file.")

        max_bytes = self.settings.MAX_UPLOAD_SIZE_MB * 1024 * 1024
        if len(file_bytes) == 0:
            raise ValidationAppError("Uploaded PDF file is empty.")
        if len(file_bytes) > max_bytes:
            raise ValidationAppError(
                f"File exceeds maximum allowed size of {self.settings.MAX_UPLOAD_SIZE_MB} MB."
            )
        if not file_bytes.startswith(b"%PDF"):
            raise ValidationAppError("File header does not match a valid PDF document.")

        safe_name = f"{uuid.uuid4().hex}_{Path(original_filename).name}"
        dest_dir = Path(self.settings.UPLOAD_DIR) / f"user_{user_id}"
        dest_dir.mkdir(parents=True, exist_ok=True)
        dest_path = dest_dir / safe_name
        dest_path.write_bytes(file_bytes)

        try:
            reader = PdfReader(str(dest_path))
            pages_text: List[tuple[int, str]] = []
            for idx, page in enumerate(reader.pages, start=1):
                extracted = page.extract_text() or ""
                if extracted.strip():
                    pages_text.append((idx, extracted))
        except Exception as exc:
            dest_path.unlink(missing_ok=True)
            raise ValidationAppError(f"Failed to parse PDF document: {exc}") from exc

        if not pages_text:
            dest_path.unlink(missing_ok=True)
            raise ValidationAppError(
                "No extractable text found in PDF. Please upload a text-based PDF rather than an un-OCR'd scan."
            )

        doc = Document(
            user_id=user_id,
            topic_id=topic_id,
            filename=safe_name,
            original_filename=Path(original_filename).name,
            file_path=str(dest_path),
            file_size_bytes=len(file_bytes),
            mime_type=content_type or "application/pdf",
            page_count=len(reader.pages),
            chunk_count=0,
            status="processing",
        )
        self.db.add(doc)
        self.db.flush()

        chunk_counter = 0
        for page_num, text in pages_text:
            for piece in chunk_text(text):
                embedding = await self.embedder.embed_text(piece)
                self.db.add(
                    DocumentChunk(
                        document_id=doc.id,
                        chunk_index=chunk_counter,
                        page_number=page_num,
                        content=piece,
                        embedding_json=embedding,
                        token_estimate=max(1, len(piece) // 4),
                    )
                )
                chunk_counter += 1

        doc.chunk_count = chunk_counter
        doc.status = "indexed"
        self.db.commit()
        self.db.refresh(doc)
        return doc

    def list_documents(self, user_id: int, topic_id: Optional[int] = None) -> List[Document]:
        stmt = (
            select(Document)
            .where(Document.user_id == user_id)
            .order_by(Document.created_at.desc(), Document.id.desc())
        )
        if topic_id is not None:
            stmt = stmt.where(Document.topic_id == topic_id)
        return list(self.db.scalars(stmt).all())

    def delete_document(self, user_id: int, document_id: int) -> None:
        doc = self.db.get(Document, document_id)
        if doc is None:
            raise EntityNotFoundError("Document not found.")
        if doc.user_id != user_id:
            raise ForbiddenError("You do not have permission to delete this document.")

        path = Path(doc.file_path)
        self.db.delete(doc)
        self.db.commit()
        path.unlink(missing_ok=True)
