"""Embedding generation service (deterministic local hash vectors + optional OpenAI-compatible embeddings)."""

import hashlib
import math
import re
from typing import List

import httpx

from app.core.config import get_settings

EMBEDDING_DIM = 384


def _local_hash_embed(text: str, dim: int = EMBEDDING_DIM) -> List[float]:
    """Deterministic L2-normalized feature-hashing embedding over unigrams and bigrams."""
    vec = [0.0] * dim
    tokens = re.findall(r"[a-z0-9]+", text.lower())
    if not tokens:
        return vec

    features = list(tokens)
    for i in range(len(tokens) - 1):
        features.append(f"{tokens[i]}_{tokens[i + 1]}")

    for feat in features:
        digest = hashlib.blake2b(feat.encode("utf-8"), digest_size=8).digest()
        idx = int.from_bytes(digest[:4], "little") % dim
        sign = 1.0 if (digest[4] & 1) == 0 else -1.0
        weight = 1.5 if "_" in feat else 1.0
        vec[idx] += sign * weight

    norm = math.sqrt(sum(v * v for v in vec))
    if norm > 0:
        vec = [v / norm for v in vec]
    return vec


class EmbeddingService:
    """Produces normalized embeddings for document chunks and search queries."""

    async def embed_text(self, text: str) -> List[float]:
        settings = get_settings()
        if (
            settings.EMBEDDING_PROVIDER.lower() == "openai_compatible"
            and settings.AI_API_KEY.strip()
        ):
            try:
                url = f"{settings.AI_BASE_URL.rstrip('/')}/embeddings"
                headers = {"Authorization": f"Bearer {settings.AI_API_KEY}"}
                async with httpx.AsyncClient(timeout=20) as client:
                    resp = await client.post(
                        url,
                        headers=headers,
                        json={"model": settings.EMBEDDING_MODEL, "input": text[:6000]},
                    )
                    resp.raise_for_status()
                    data = resp.json()
                    vec = data["data"][0]["embedding"]
                    norm = math.sqrt(sum(v * v for v in vec)) or 1.0
                    return [v / norm for v in vec]
            except Exception:
                # Fall back deterministically if remote embedding API fails
                return _local_hash_embed(text)
        return _local_hash_embed(text)
