import pytest
from fastapi import HTTPException

from app.core.config import settings
from app.vision_ocr import extract_document_text


def test_ocr_space_request_and_extraction(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")

    captured = {}

    class FakeResponse:
        def raise_for_status(self):
            pass

        def json(self):
            return {
                "ParsedResults": [
                    {"ParsedText": "Passenger: Alex Morgan"},
                    {"ParsedText": "PNR: ABC123"},
                ]
            }

    def fake_post(url, **kwargs):
        captured["url"] = url
        captured.update(kwargs)
        return FakeResponse()

    monkeypatch.setattr("app.vision_ocr.httpx.post", fake_post)

    result = extract_document_text(b"sample-ticket-image")

    assert "Alex Morgan" in result
    assert "ABC123" in result
    assert captured["headers"] == {"apikey": "test-ocr-key"}
    assert captured["data"]["language"] == "eng"
    assert captured["data"]["OCREngine"] == "2"
    assert captured["files"]["file"][1] == b"sample-ticket-image"


def test_ocr_space_failure_returns_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")

    def failed_provider(image):
        raise RuntimeError("Provider unavailable")

    monkeypatch.setattr("app.vision_ocr._ocr_space", failed_provider)

    with pytest.raises(HTTPException) as error:
        extract_document_text(b"sample")

    assert error.value.status_code == 503
    assert "OCR provider" in error.value.detail


def test_empty_ocr_space_result_returns_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")
    monkeypatch.setattr("app.vision_ocr._ocr_space", lambda image: "  ")

    with pytest.raises(HTTPException) as error:
        extract_document_text(b"sample")

    assert error.value.status_code == 503


def test_no_configured_provider_returns_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", None)

    with pytest.raises(HTTPException) as error:
        extract_document_text(b"sample")

    assert error.value.status_code == 503
    assert "No OCR provider is configured" in error.value.detail
