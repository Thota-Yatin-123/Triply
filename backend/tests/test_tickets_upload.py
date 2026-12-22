"""Upload endpoints: images + OCR, type sniffing and failure handling."""

import pymupdf
import pytest
from fastapi.testclient import TestClient

from app import tickets
from app.core.auth import get_current_user
from app.main import app

client = TestClient(app)

app.dependency_overrides[get_current_user] = lambda: {
    "id": "test-user",
    "email": "test@example.com",
    "user_metadata": {},
}

TICKET_TEXT = (
    "FLIGHT BOOKING CONFIRMATION\n"
    "Passenger Name: Alex Morgan\n"
    "Airline: Example Airways\n"
    "Flight Number: EX 204\n"
    "From: Chennai (MAA)\n"
    "To: Mumbai (BOM)\n"
    "Departure Date: 22 Dec 2026\n"
    "Departure Time: 09:30\n"
    "PNR: ABC123\n"
    "Seat Number: 14A"
)


@pytest.fixture(autouse=True)
def mock_ocr_provider(monkeypatch):
    """Mock the OCR provider for upload endpoint tests."""
    monkeypatch.setattr(
        tickets,
        "extract_document_text",
        lambda image_bytes: TICKET_TEXT,
    )


def ticket_image(fmt: str) -> bytes:
    document = pymupdf.open()
    page = document.new_page()
    page.insert_textbox(pymupdf.Rect(72, 72, 520, 500), TICKET_TEXT, fontsize=18)
    data = page.get_pixmap(dpi=200).tobytes(fmt)
    document.close()
    return data


def text_pdf(text: str = TICKET_TEXT) -> bytes:
    document = pymupdf.open()
    document.new_page().insert_textbox(
        pymupdf.Rect(72, 72, 520, 500), text, fontsize=12
    )
    data = document.tobytes()
    document.close()
    return data


def post(path: str, content: bytes, name: str = "ticket.bin", mime: str = "x/y"):
    return client.post(path, files={"file": (name, content, mime)})


@pytest.mark.parametrize(("fmt", "name"), [("png", "t.png"), ("jpeg", "t.jpg")])
def test_parse_image_runs_ocr_and_parser(fmt, name):
    response = post("/tickets/parse/image", ticket_image(fmt), name)

    assert response.status_code == 200
    body = response.json()
    assert body["extraction_method"] == "ocr"
    ticket = body["ticket"]
    assert ticket["transport_type"] == "flight"
    assert ticket["service_number"] == "EX 204"
    assert ticket["origin_code"] == "MAA"
    assert ticket["destination_code"] == "BOM"
    assert ticket["departure"] == "2026-12-22T09:30:00"
    assert ticket["booking_reference"] == "ABC123"


def test_unified_endpoint_accepts_pdf_and_image_whatever_they_are_called():
    pdf = post("/tickets/parse", text_pdf(), "ticket.jpg")
    image = post("/tickets/parse", ticket_image("png"), "ticket.pdf")

    assert pdf.status_code == 200
    assert pdf.json()["extraction_method"] == "text"
    assert pdf.json()["ticket"]["service_number"] == "EX 204"
    assert image.status_code == 200
    assert image.json()["extraction_method"] == "ocr"


def test_response_always_has_a_ticket_object_with_every_key():
    response = post("/tickets/parse", text_pdf("Hello there, this is plain text."))

    assert response.status_code == 200
    ticket = response.json()["ticket"]
    assert ticket["transport_type"] == "unknown"
    assert "passenger" in ticket
    assert ticket["origin"] is None


def test_unsupported_file_type_is_rejected():
    response = post("/tickets/parse", b"just some text, not a ticket")

    assert response.status_code == 400
    assert "Unsupported" in response.json()["detail"]


def test_empty_upload_is_rejected():
    response = post("/tickets/parse", b"")

    assert response.status_code == 400
    assert "empty" in response.json()["detail"]


def test_pdf_sent_to_image_endpoint_is_rejected():
    response = post("/tickets/parse/image", text_pdf())

    assert response.status_code == 400
    assert "PNG or JPEG" in response.json()["detail"]


def test_corrupt_image_is_reported_not_crashed():
    response = post("/tickets/parse/image", b"\x89PNG\r\n\x1a\n" + b"garbage" * 20)

    assert response.status_code == 422
    assert response.json()["detail"] == "Could not read this image"


def test_corrupt_pdf_is_reported_not_crashed():
    response = post("/tickets/parse/pdf", b"%PDF-1.7\nthis is not a real pdf")

    assert response.status_code == 422


def test_oversized_upload_is_rejected(monkeypatch):
    monkeypatch.setattr(tickets, "MAX_FILE_SIZE", 1024)

    response = post("/tickets/parse", b"%PDF-" + b"0" * 2048)

    assert response.status_code == 413
    assert "15 MB" in response.json()["detail"]


def test_password_protected_pdf_is_rejected():
    document = pymupdf.open()
    document.new_page().insert_text((72, 72), TICKET_TEXT)
    protected = document.tobytes(
        encryption=pymupdf.PDF_ENCRYPT_AES_256,
        owner_pw="owner",
        user_pw="user",
    )
    document.close()

    response = post("/tickets/parse", protected)

    assert response.status_code == 422
    assert "Password" in response.json()["detail"]


def test_blank_page_gives_a_clear_no_text_error(monkeypatch):
    monkeypatch.setattr(
        tickets,
        "extract_document_text",
        lambda image_bytes: "",
    )
    document = pymupdf.open()
    document.new_page()
    blank = document.tobytes()
    document.close()

    response = post("/tickets/parse/pdf", blank)

    assert response.status_code == 422
    assert "No readable ticket text" in response.json()["detail"]


def test_ocr_failure_returns_503_with_guidance(monkeypatch):
    from fastapi import HTTPException

    def boom(*args, **kwargs):
        raise HTTPException(
            status_code=503,
            detail="All configured OCR providers are temporarily unavailable.",
        )

    monkeypatch.setattr(tickets, "extract_document_text", boom)

    response = post("/tickets/parse/image", ticket_image("png"))

    assert response.status_code == 503
    assert "OCR providers" in response.json()["detail"]


def test_raw_ticket_text_is_not_printed(capsys):
    post("/tickets/parse/pdf", text_pdf())

    assert "Alex Morgan" not in capsys.readouterr().out
