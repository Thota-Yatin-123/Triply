"""Multi-provider document OCR with automatic fallback."""

import base64
import logging
from typing import Any

import httpx
import pymupdf
from fastapi import HTTPException

from app.core.config import settings

logger = logging.getLogger(__name__)

OCR_SPACE_URL = "https://api.ocr.space/parse/image"
VISION_API_URL = "https://vision.googleapis.com/v1/images:annotate"
OCR_SPACE_MAX_BYTES = 1_000_000


def _prepare_ocr_space_image(image_bytes: bytes) -> bytes:
    """Compress oversized images to fit OCR.space's upload limit."""
    if len(image_bytes) <= OCR_SPACE_MAX_BYTES:
        return image_bytes

    document = pymupdf.open(stream=image_bytes)
    try:
        page = document[0]

        for scale in (0.85, 0.7, 0.55, 0.4, 0.3):
            pixmap = page.get_pixmap(
                matrix=pymupdf.Matrix(scale, scale),
                alpha=False,
            )
            compressed = pixmap.tobytes("jpeg", jpg_quality=75)

            if len(compressed) <= OCR_SPACE_MAX_BYTES:
                return compressed
    finally:
        document.close()

    raise ValueError("Image exceeds OCR.space upload limit after compression")


def _ocr_space(image_bytes: bytes) -> str:
    api_key = settings.ocr_space_api_key
    if not api_key:
        raise ValueError("OCR.space is not configured")

    image = _prepare_ocr_space_image(image_bytes)

    response = httpx.post(
        OCR_SPACE_URL,
        headers={"apikey": api_key},
        files={"file": ("ticket.jpg", image, "image/jpeg")},
        data={
            "language": "eng",
            "isOverlayRequired": "false",
            "detectOrientation": "true",
            "scale": "true",
            "OCREngine": "2",
        },
        timeout=httpx.Timeout(45.0, connect=10.0),
    )
    response.raise_for_status()

    data: Any = response.json()

    if not isinstance(data, dict) or data.get("IsErroredOnProcessing"):
        raise ValueError("OCR.space could not process the image")

    results = data.get("ParsedResults")
    if not isinstance(results, list):
        raise ValueError("OCR.space returned an invalid response")

    return "\n".join(
        str(result.get("ParsedText") or "").strip()
        for result in results
        if isinstance(result, dict)
    ).strip()


def _google_vision(image_bytes: bytes) -> str:
    api_key = settings.google_cloud_vision_api_key
    if not api_key:
        raise ValueError("Google Vision is not configured")

    payload = {
        "requests": [
            {
                "image": {
                    "content": base64.b64encode(image_bytes).decode("ascii"),
                },
                "features": [{"type": "DOCUMENT_TEXT_DETECTION"}],
            }
        ]
    }

    response = httpx.post(
        VISION_API_URL,
        params={"key": api_key},
        json=payload,
        timeout=httpx.Timeout(30.0, connect=10.0),
    )
    response.raise_for_status()

    data: Any = response.json()
    responses = data.get("responses") if isinstance(data, dict) else None

    if not isinstance(responses, list) or not responses:
        raise ValueError("Google Vision returned an invalid response")

    result = responses[0]
    if not isinstance(result, dict) or result.get("error"):
        raise ValueError("Google Vision could not process the image")

    annotation = result.get("fullTextAnnotation") or {}
    if not isinstance(annotation, dict):
        return ""

    return str(annotation.get("text") or "").strip()


def extract_document_text(image_bytes: bytes) -> str:
    """Try configured OCR providers in priority order."""
    providers = []

    if settings.ocr_space_api_key:
        providers.append(("OCR.space", _ocr_space))

    if settings.google_cloud_vision_api_key:
        providers.append(("Google Vision", _google_vision))

    if not providers:
        raise HTTPException(
            status_code=503,
            detail="No OCR provider is configured.",
        )

    for name, provider in providers:
        try:
            text = provider(image_bytes)

            if text.strip():
                logger.info("%s OCR completed successfully", name)
                return text.strip()

            logger.warning("%s OCR returned no readable text", name)

        except Exception as exc:
            logger.warning(
                "%s OCR failed (%s)",
                name,
                type(exc).__name__,
            )

    raise HTTPException(
        status_code=503,
        detail=(
            "All configured OCR providers are temporarily unavailable. "
            "Please try again."
        ),
    )
