import pymupdf
import pytest
from fastapi.testclient import TestClient

from app.core.auth import get_current_user
from app.main import app

client = TestClient(app)


@pytest.fixture(autouse=True)
def mock_vision_ocr(monkeypatch):
    """Keep ticket extraction tests independent of Google's live API."""
    monkeypatch.setattr(
        "app.tickets.extract_document_text",
        lambda image_bytes: (
            "FLIGHT BOOKING CONFIRMATION\\n"
            "Passenger Name: Alex Morgan\\n"
            "Flight Number: EX 204\\n"
            "From: Chennai\\n"
            "To: Mumbai\\n"
            "Departure Date: 22 Dec 2026\\n"
            "Departure Time: 09:30\\n"
            "Booking Reference: ABC123"
        ),
    )


app.dependency_overrides[get_current_user] = lambda: {
    "id": "test-user",
    "email": "test@example.com",
    "user_metadata": {},
}


def create_text_pdf(text: str) -> bytes:
    document = pymupdf.open()
    page = document.new_page()
    page.insert_text((72, 72), text)
    content = document.tobytes()
    document.close()
    return content


def create_scanned_pdf(text: str) -> bytes:
    source_document = pymupdf.open()
    source_page = source_document.new_page()
    source_page.insert_textbox(
        pymupdf.Rect(72, 72, 520, 500),
        text,
        fontsize=18,
    )
    pixmap = source_page.get_pixmap(dpi=200)
    image_bytes = pixmap.tobytes("png")
    source_document.close()

    document = pymupdf.open()
    page = document.new_page()
    page.insert_image(page.rect, stream=image_bytes)
    content = document.tobytes()
    document.close()
    return content


def test_extract_selectable_text_pdf():
    pdf = create_text_pdf(
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai (MAA)\n"
        "To: Mumbai (BOM)\n"
        "Departure Date: 22 Dec 2026\n"
        "Departure Time: 09:30"
    )

    response = client.post(
        "/tickets/extract/pdf",
        files={"file": ("ticket.pdf", pdf, "application/pdf")},
    )

    assert response.status_code == 200
    result = response.json()

    assert result["status"] == "extracted"
    assert result["extraction_method"] == "text"
    assert result["page_count"] == 1
    assert "Alex Morgan" in result["text"]


def test_parse_selectable_text_pdf():
    pdf = create_text_pdf(
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Airline: Example Airways\n"
        "Flight Number: EX 204\n"
        "From: Chennai (MAA)\n"
        "To: Mumbai (BOM)\n"
        "Departure Date: 22 Dec 2026\n"
        "Departure Time: 09:30\n"
        "PNR: ABC123"
    )

    response = client.post(
        "/tickets/parse/pdf",
        files={"file": ("ticket.pdf", pdf, "application/pdf")},
    )

    assert response.status_code == 200
    result = response.json()

    assert result["status"] == "parsed"
    assert result["ticket"]["transport_type"] == "flight"
    assert result["ticket"]["passenger"] == "Alex Morgan"
    assert result["ticket"]["service_number"] == "EX 204"
    assert result["ticket"]["booking_reference"] == "ABC123"


def test_extract_scanned_pdf():
    pdf = create_scanned_pdf(
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai\n"
        "To: Mumbai"
    )

    response = client.post(
        "/tickets/extract/pdf",
        files={"file": ("scanned.pdf", pdf, "application/pdf")},
    )

    assert response.status_code == 200
    result = response.json()

    assert result["extraction_method"] == "ocr"
    assert result["ocr_pages"] == [1]
    assert "Alex Morgan" in result["text"]


def test_reject_non_pdf_upload():
    response = client.post(
        "/tickets/extract/pdf",
        files={"file": ("ticket.txt", b"not a PDF", "text/plain")},
    )

    assert response.status_code == 400
    assert response.json()["detail"] == "The uploaded file is not a valid PDF"


def test_reject_oversized_pdf():
    response = client.post(
        "/tickets/extract/pdf",
        files={
            "file": (
                "large.pdf",
                b"%PDF-" + b"x" * (15 * 1024 * 1024),
                "application/pdf",
            )
        },
    )

    assert response.status_code == 413


def test_extract_multi_page_pdf():
    document = pymupdf.open()

    first_page = document.new_page()
    first_page.insert_text(
        (72, 72),
        "Passenger Name: Alex Morgan\\nBooking Reference: ABC123",
    )

    second_page = document.new_page()
    second_page.insert_text(
        (72, 72),
        "Flight Number: EX 204\\nDeparture Date: 22 Dec 2026",
    )

    pdf = document.tobytes()
    document.close()

    response = client.post(
        "/tickets/extract/pdf",
        files={"file": ("multi_page.pdf", pdf, "application/pdf")},
    )

    assert response.status_code == 200
    result = response.json()

    assert result["page_count"] == 2
    assert result["extraction_method"] == "text"
    assert "Alex Morgan" in result["text"]
    assert "EX 204" in result["text"]


def test_extract_mixed_text_and_scanned_pdf():
    document = pymupdf.open()

    first_page = document.new_page()
    first_page.insert_text(
        (72, 72),
        "Passenger Name: Alex Morgan\nFlight Number: EX 204",
    )

    scanned_pdf = create_scanned_pdf(
        "From: Chennai\nTo: Mumbai\nBooking Reference: ABC123"
    )
    scanned_document = pymupdf.open(
        stream=scanned_pdf,
        filetype="pdf",
    )
    document.insert_pdf(scanned_document)

    pdf = document.tobytes()
    scanned_document.close()
    document.close()

    response = client.post(
        "/tickets/extract/pdf",
        files={"file": ("mixed.pdf", pdf, "application/pdf")},
    )

    assert response.status_code == 200
    result = response.json()

    assert result["page_count"] == 2
    assert result["extraction_method"] == "mixed"
    assert result["ocr_pages"] == [2]
    assert "Alex Morgan" in result["text"]
    assert "Chennai" in result["text"]
    assert "Mumbai" in result["text"]


def create_image(kind: str, text: str) -> bytes:
    document = pymupdf.open()
    page = document.new_page(width=600, height=400)
    page.insert_textbox(
        pymupdf.Rect(40, 40, 560, 360),
        text,
        fontsize=22,
    )
    image = page.get_pixmap(dpi=200).tobytes(kind)
    document.close()
    return image


def test_extract_png_image():
    image = create_image(
        "png",
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai\n"
        "To: Mumbai",
    )

    response = client.post(
        "/tickets/extract/image",
        files={"file": ("ticket.png", image, "image/png")},
    )

    assert response.status_code == 200
    result = response.json()
    assert result["extraction_method"] == "ocr"
    assert "Alex Morgan" in result["text"]


def test_extract_jpeg_image():
    image = create_image(
        "jpeg",
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai\n"
        "To: Mumbai",
    )

    response = client.post(
        "/tickets/extract/image",
        files={"file": ("ticket.jpg", image, "image/jpeg")},
    )

    assert response.status_code == 200
    result = response.json()
    assert result["extraction_method"] == "ocr"
    assert "Alex Morgan" in result["text"]


def test_extract_rotated_scanned_pdf():
    pdf = create_scanned_pdf(
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai\n"
        "To: Mumbai\n"
        "Departure Date: 22 Dec 2026\n"
        "Departure Time: 09:30\n"
        "Booking Reference: ABC123"
    )

    document = pymupdf.open(stream=pdf, filetype="pdf")
    document[0].set_rotation(90)
    rotated_pdf = document.tobytes()
    document.close()

    response = client.post(
        "/tickets/extract/pdf",
        files={"file": ("rotated.pdf", rotated_pdf, "application/pdf")},
    )

    assert response.status_code == 200
    result = response.json()
    assert result["extraction_method"] == "ocr"
    assert "Alex Morgan" in result["text"]
    assert "EX 204" in result["text"]


def test_extract_low_resolution_compressed_jpeg():
    document = pymupdf.open()
    page = document.new_page(width=600, height=400)
    page.insert_textbox(
        pymupdf.Rect(40, 40, 560, 360),
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai\n"
        "To: Mumbai\n"
        "Booking Reference: ABC123",
        fontsize=22,
    )

    image = page.get_pixmap(dpi=90).tobytes(
        "jpeg",
        jpg_quality=35,
    )
    document.close()

    response = client.post(
        "/tickets/extract/image",
        files={"file": ("compressed.jpg", image, "image/jpeg")},
    )

    assert response.status_code == 200
    result = response.json()
    assert "Alex Morgan" in result["text"]
    assert "EX 204" in result["text"]


def test_extract_low_contrast_scanned_ticket():
    document = pymupdf.open()
    page = document.new_page(width=600, height=400)

    page.insert_textbox(
        pymupdf.Rect(40, 40, 560, 360),
        "FLIGHT BOOKING CONFIRMATION\n"
        "Passenger Name: Alex Morgan\n"
        "Flight Number: EX 204\n"
        "From: Chennai\n"
        "To: Mumbai\n"
        "Booking Reference: ABC123",
        fontsize=20,
        color=(0.65, 0.65, 0.65),
    )

    image = page.get_pixmap(dpi=150).tobytes("png")
    document.close()

    response = client.post(
        "/tickets/extract/image",
        files={"file": ("faint.png", image, "image/png")},
    )

    assert response.status_code == 200
    result = response.json()
    assert "Alex Morgan" in result["text"]
    assert "EX 204" in result["text"]
