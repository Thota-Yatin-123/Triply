import base64

from app.core.config import settings
from app.vision_ocr import extract_document_text


def test_vision_uses_document_text_detection(monkeypatch):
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


def test_vision_rejects_missing_api_key(monkeypatch):
    import pytest
    from fastapi import HTTPException

    monkeypatch.setattr(
        settings,
        "google_cloud_vision_api_key",
        None,
    )

    with pytest.raises(HTTPException) as error:
        extract_document_text(b"sample")

    assert error.value.status_code == 503
