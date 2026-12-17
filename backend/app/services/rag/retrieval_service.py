"""Semantic retrieval service using FAISS with automatic numpy cosine fallback."""

import re
from typing import Any, Dict, List, Optional

import numpy as np
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.document import Document, DocumentChunk
from app.services.rag.embedding_service import EmbeddingService

try:
    import faiss  # type: ignore
    HAS_FAISS = True
except Exception:
    faiss = None
    HAS_FAISS = False


class RetrievalService:
    """Retrieves relevant uploaded PDF chunks for a user query."""

    def __init__(self, db: Session) -> None:
        self.db = db
        self.embedder = EmbeddingService()

    async def search(
        self,
        user_id: int,
        query: str,
        topic_id: Optional[int] = None,
        top_k: int = 4,
        min_score: float = 0.14,
    ) -> Dict[str, Any]:
        stmt = (
            select(DocumentChunk, Document)
            .join(Document, Document.id == DocumentChunk.document_id)
            .where(Document.user_id == user_id)
        )
        if topic_id is not None:
            stmt = stmt.where((Document.topic_id == topic_id) | (Document.topic_id.is_(None)))

        rows = list(self.db.execute(stmt).all())
        if not rows:
            return {
                "query": query,
                "sufficient_context": False,
                "results": [],
                "message": "No uploaded study materials found. Using general teaching knowledge.",
            }

        query_vec = np.array(await self.embedder.embed_text(query), dtype=np.float32)
        query_tokens = {tok for tok in re.findall(r"[a-z0-9]+", query.lower()) if len(tok) > 2}

        valid_rows: List[tuple[DocumentChunk, Document]] = []
        vectors: List[List[float]] = []
        for chunk, doc in rows:
            emb = chunk.embedding_json or []
            if len(emb) == len(query_vec):
                valid_rows.append((chunk, doc))
                vectors.append(emb)

        if not valid_rows:
            return {
                "query": query,
                "sufficient_context": False,
                "results": [],
                "message": "Uploaded documents had no matching vector dimensions.",
            }

        mat = np.array(vectors, dtype=np.float32)
        if HAS_FAISS and faiss is not None:
            index = faiss.IndexFlatIP(mat.shape[1])
            index.add(mat)
            scores_arr, indices_arr = index.search(query_vec.reshape(1, -1), min(top_k, len(valid_rows)))
            ranked_pairs = [
                (int(indices_arr[0][i]), float(scores_arr[0][i]))
                for i in range(len(indices_arr[0]))
                if int(indices_arr[0][i]) >= 0
            ]
        else:
            sims = mat @ query_vec
            top_indices = np.argsort(-sims)[:top_k]
            ranked_pairs = [(int(idx), float(sims[idx])) for idx in top_indices]

        results: List[Dict[str, Any]] = []
        for idx, cosine_score in ranked_pairs:
            chunk, doc = valid_rows[idx]
            chunk_tokens = set(re.findall(r"[a-z0-9]+", chunk.content.lower()))
            lexical_bonus = (
                0.08 * len(query_tokens & chunk_tokens) / max(1, len(query_tokens))
                if query_tokens
                else 0.0
            )
            combined_score = round(cosine_score + lexical_bonus, 4)
            if combined_score >= min_score:
                results.append(
                    {
                        "document_id": doc.id,
                        "document_name": doc.original_filename,
                        "page_number": chunk.page_number,
                        "chunk_index": chunk.chunk_index,
                        "score": combined_score,
                        "content": chunk.content,
                    }
                )

        results.sort(key=lambda r: r["score"], reverse=True)
        sufficient = len(results) > 0
        message = (
            f"Retrieved {len(results)} relevant passage(s) from uploaded study materials."
            if sufficient
            else "Uploaded documents did not contain sufficiently relevant information for this query."
        )
        return {
            "query": query,
            "sufficient_context": sufficient,
            "results": results,
            "message": message,
        }
