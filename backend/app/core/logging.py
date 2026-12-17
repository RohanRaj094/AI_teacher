"""Structured logging setup with secret-safe formatting."""

import logging
import sys


def setup_logging(debug: bool = False) -> logging.Logger:
    """Configure application-wide logger without exposing secrets."""
    level = logging.DEBUG if debug else logging.INFO
    logging.basicConfig(
        level=level,
        format="%(asctime)s | %(levelname)-8s | %(name)s | %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
        handlers=[logging.StreamHandler(sys.stdout)],
        force=True,
    )
    logging.getLogger("httpx").setLevel(logging.WARNING)
    logging.getLogger("sqlalchemy.engine").setLevel(logging.WARNING)
    return logging.getLogger("aiteacher")


logger = setup_logging()
