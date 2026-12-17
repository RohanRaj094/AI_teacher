"""Study materials upload and RAG retrieval routes."""

from typing import List, Optional

from fastapi import APIRouter, Depends, File, Form, Query, UploadFile
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.database.session import get_db
from app.models.user import User
from app.schemas.domain import DocumentResponse, DocumentSearchRequest, DocumentSearchResponse
from app.services.rag.document_service import DocumentService
from app.services.rag.retrieval_service import RetrievalService

router = APIRouter(prefix="/documents", tags=["Study Materials & RAG"])


@router.post("/upload", response_model=DocumentResponse, status_code=201)
async def upload_document(
    file: UploadFile = File(...),
    topic_id: Optional[int] = Form(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DocumentResponse:
    file_bytes = await file.read()
    doc = await DocumentService(db).upload_pdf(
        user_id=current_user.id,
        original_filename=file.filename or "study_material.pdf",
        content_type=file.content_type,
        file_bytes=file_bytes,
        topic_id=topic_id,
    )
    return DocumentResponse.model_validate(doc)


@router.get("", response_model=List[DocumentResponse])
def list_documents(
    topic_id: Optional[int] = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[DocumentResponse]:
    docs = DocumentService(db).list_documents(current_user.id, topic_id=topic_id)
    return [DocumentResponse.model_validate(d) for d in docs]


@router.delete("/{document_id}", status_code=204)
def delete_document(
    document_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    DocumentService(db).delete_document(current_user.id, document_id)


@router.post("/search", response_model=DocumentSearchResponse)
async def search_documents(
    req: DocumentSearchRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DocumentSearchResponse:
    res = await RetrievalService(db).search(
        user_id=current_user.id,
        query=req.query,
        topic_id=req.topic_id,
        top_k=req.top_k,
    )
    return DocumentSearchResponse(**res)
