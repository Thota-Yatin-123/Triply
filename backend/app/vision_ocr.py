"""Google Cloud Vision document OCR."""

import base64
import logging
from typing import Any

import httpx
from fastapi import HTTPException

from app.core.config import settings

logger = logging.getLogger(__name__)

VISION_API_URL = "https://vision.googleapis.com/v1/images:annotate"


def extract_document_text(image_bytes: bytes) -> str:
    """Extract dense document text using Google Cloud Vision."""
    api_key = settings.google_cloud_vision_api_key

    if not api_key:
        raise HTTPException(
            status_code=503,
            detail="Google Cloud Vision OCR is not configured.",
        )

    payload = {
        "requests": [
            {
                "image": {
                    "content": base64.b64encode(image_bytes).decode("ascii"),
                },
                "features": [
                    {"type": "DOCUMENT_TEXT_DETECTION"},
                ],
            }
        ]
    }

    try:
        response = httpx.post(
            VISION_API_URL,
            params={"key": api_key},
            json=payload,
            timeout=httpx.Timeout(30.0, connect=10.0),
        )
        response.raise_for_status()
        data: Any = response.json()

    except httpx.TimeoutException as exc:
        logger.warning("Google Vision OCR timed out")
        raise HTTPException(
            status_code=504,
            detail="Ticket OCR timed out. Please try again.",
        ) from exc

    except httpx.HTTPStatusError as exc:
        logger.error(
            "Google Vision OCR returned HTTP status %s",
            exc.response.status_code,
        )
        raise HTTPException(
            status_code=503,
            detail="Google Vision OCR is temporarily unavailable.",
        ) from exc

    except (httpx.RequestError, ValueError) as exc:
        logger.warning(
            "Google Vision OCR request failed: %s",
            type(exc).__name__,
        )
        raise HTTPException(
            status_code=503,
            detail="Google Vision OCR is temporarily unavailable.",
        ) from exc

    responses = data.get("responses") if isinstance(data, dict) else None

    if not isinstance(responses, list) or not responses:
        raise HTTPException(
            status_code=503,
            detail="Google Vision returned an invalid OCR response.",
        )

    result = responses[0]

    if not isinstance(result, dict):
        raise HTTPException(
            status_code=503,
            detail="Google Vision returned an invalid OCR response.",
        )

    error = result.get("error")
    if error:
        logger.error(
            "Google Vision OCR API error: code=%s status=%s",
            error.get("code") if isinstance(error, dict) else None,
            error.get("status") if isinstance(error, dict) else None,
        )
        raise HTTPException(
            status_code=503,
            detail="Google Vision could not process this document.",
        )

    annotation = result.get("fullTextAnnotation") or {}

    if not isinstance(annotation, dict):
        return ""

    return str(annotation.get("text") or "").strip()
