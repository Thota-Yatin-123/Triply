import base64

import pytest
from fastapi import HTTPException

from app.core.config import settings
from app.vision_ocr import extract_document_text


def test_ocr_space_request_and_extraction(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")
    monkeypatch.setattr(settings, "google_cloud_vision_api_key", None)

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


def test_vision_uses_document_text_detection(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", None)
    monkeypatch.setattr(
        settings,
        "google_cloud_vision_api_key",
        "test-api-key",
    )

    captured = {}

    class FakeResponse:
        def raise_for_status(self):
            pass

        def json(self):
            return {
                "responses": [
                    {
                        "fullTextAnnotation": {
                            "text": "Passenger: Alex Morgan\nPNR: ABC123"
                        }
                    }
                ]
            }

    def fake_post(url, **kwargs):
        captured["url"] = url
        captured.update(kwargs)
        return FakeResponse()

    monkeypatch.setattr("app.vision_ocr.httpx.post", fake_post)

    image_bytes = b"sample-ticket-image"
    result = extract_document_text(image_bytes)

    assert "Alex Morgan" in result
    assert "ABC123" in result
    assert captured["params"] == {"key": "test-api-key"}

    request = captured["json"]["requests"][0]
    assert request["features"] == [{"type": "DOCUMENT_TEXT_DETECTION"}]

    decoded = base64.b64decode(request["image"]["content"])
    assert decoded == image_bytes


def test_ocr_space_failure_falls_back_to_google_vision(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")
    monkeypatch.setattr(
        settings,
        "google_cloud_vision_api_key",
        "test-vision-key",
    )

    calls = []

    def failed_ocr_space(image_bytes):
        calls.append("ocr_space")
        raise RuntimeError("OCR.space unavailable")

    def successful_vision(image_bytes):
        calls.append("google_vision")
        return "Passenger: Alex Morgan"

    monkeypatch.setattr(
        "app.vision_ocr._ocr_space",
        failed_ocr_space,
    )
    monkeypatch.setattr(
        "app.vision_ocr._google_vision",
        successful_vision,
    )

    result = extract_document_text(b"sample")

    assert result == "Passenger: Alex Morgan"
    assert calls == ["ocr_space", "google_vision"]


def test_empty_ocr_space_result_falls_back_to_google_vision(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")
    monkeypatch.setattr(
        settings,
        "google_cloud_vision_api_key",
        "test-vision-key",
    )

    monkeypatch.setattr(
        "app.vision_ocr._ocr_space",
        lambda image: "  ",
    )
    monkeypatch.setattr(
        "app.vision_ocr._google_vision",
        lambda image: "PNR: ABC123",
    )

    assert extract_document_text(b"sample") == "PNR: ABC123"


def test_google_vision_failure_returns_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", "test-ocr-key")
    monkeypatch.setattr(
        settings,
        "google_cloud_vision_api_key",
        "test-vision-key",
    )

    def failed_provider(image):
        raise RuntimeError("Provider unavailable")

    monkeypatch.setattr(
        "app.vision_ocr._ocr_space",
        failed_provider,
    )
    monkeypatch.setattr(
        "app.vision_ocr._google_vision",
        failed_provider,
    )

    with pytest.raises(HTTPException) as error:
        extract_document_text(b"sample")

    assert error.value.status_code == 503
    assert "OCR providers" in error.value.detail


def test_no_configured_provider_returns_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "ocr_space_api_key", None)
    monkeypatch.setattr(settings, "google_cloud_vision_api_key", None)

    with pytest.raises(HTTPException) as error:
        extract_document_text(b"sample")

    assert error.value.status_code == 503
    assert "No OCR provider is configured" in error.value.detail
