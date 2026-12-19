import logging
import re
import subprocess
from typing import Annotated, Any

import pymupdf
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from fastapi.concurrency import run_in_threadpool

from app.core.auth import get_current_user
from app.ticket_parser import parse_ticket

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/tickets", tags=["Tickets"])

MAX_FILE_SIZE = 15 * 1024 * 1024
MAX_PAGES = 100
MAX_OCR_PAGES = 10
MAX_TEXT_LENGTH = 200_000
MIN_PAGE_TEXT_LENGTH = 30
MAX_IMAGE_PIXELS = 40_000_000

PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
JPEG_MAGIC = b"\xff\xd8\xff"


def _sniff_kind(content: bytes) -> str | None:
    """Real file type from the first bytes, whatever the file is called."""
    if content.startswith(b"%PDF-"):
        return "pdf"
    if content.startswith(PNG_MAGIC):
        return "png"
    if content.startswith(JPEG_MAGIC):
        return "jpeg"
    return None


async def _read_upload(file: UploadFile) -> bytes:
    try:
        content = await file.read(MAX_FILE_SIZE + 1)
    finally:
        await file.close()

    if len(content) > MAX_FILE_SIZE:
        raise HTTPException(
            status_code=413,
            detail="The file exceeds the 15 MB upload limit",
        )
    if not content:
        raise HTTPException(status_code=400, detail="The uploaded file is empty")
    return content


def _image_to_pdf(content: bytes, kind: str) -> bytes:
    """Wrap an image in a PDF sized for the 200 DPI OCR pipeline."""
    try:
        image = pymupdf.open(stream=content, filetype=kind)
    except Exception as exc:
        raise HTTPException(
            status_code=422,
            detail="Could not read this image",
        ) from exc

    try:
        if image.page_count < 1:
            raise HTTPException(status_code=422, detail="Could not read this image")

        rect = image[0].rect
        width, height = rect.width, rect.height

        if width <= 0 or height <= 0:
            raise HTTPException(status_code=422, detail="Invalid image dimensions")

        if width * height > MAX_IMAGE_PIXELS:
            raise HTTPException(
                status_code=413,
                detail="The image resolution is too large",
            )

        pdf = pymupdf.open()
        try:
            page = pdf.new_page(
                width=width * 72 / 200,
                height=height * 72 / 200,
            )
            page.insert_image(page.rect, stream=content)
            return pdf.tobytes()
        finally:
            pdf.close()

    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=422,
            detail="Could not read this image",
        ) from exc
    finally:
        image.close()


def _correct_page_orientation(page: pymupdf.Page) -> None:
    """Rotate a scanned page when Tesseract confidently detects its orientation."""
    try:
        pixmap = page.get_pixmap(dpi=150, alpha=False)
        result = subprocess.run(
            ["tesseract", "stdin", "stdout", "-l", "osd", "--psm", "0"],
            input=pixmap.tobytes("png"),
            capture_output=True,
            timeout=15,
            check=False,
        )

        if result.returncode != 0:
            return

        output = result.stdout.decode("utf-8", errors="replace")
        rotation = re.search(r"Rotate:\s*(0|90|180|270)", output)
        confidence = re.search(
            r"Orientation confidence:\s*([0-9.]+)",
            output,
        )

        if not rotation or not confidence:
            return

        degrees = int(rotation.group(1))
        score = float(confidence.group(1))

        if degrees and score >= 5:
            page.set_rotation((page.rotation + degrees) % 360)

    except (OSError, subprocess.SubprocessError, ValueError):
        return


def _extract_pdf_bytes(content: bytes) -> dict[str, Any]:
    """Blocking text extraction with OCR for pages that have no text layer."""
    try:
        document = pymupdf.open(stream=content, filetype="pdf")
    except Exception as exc:
        raise HTTPException(
            status_code=422,
            detail="Could not read this PDF",
        ) from exc

    try:
        if document.needs_pass:
            raise HTTPException(
                status_code=422,
                detail="Password-protected PDFs are not supported",
            )

        page_count = document.page_count

        if page_count > MAX_PAGES:
            raise HTTPException(
                status_code=413,
                detail="PDF exceeds the 100-page limit",
            )

        page_texts: list[str] = []
        ocr_pages: list[int] = []

        for page_index, page in enumerate(document):
            page_text = page.get_text("text").strip()

            if len(page_text) < MIN_PAGE_TEXT_LENGTH:
                if len(ocr_pages) >= MAX_OCR_PAGES:
                    raise HTTPException(
                        status_code=413,
                        detail="OCR is limited to 10 scanned pages per file",
                    )

                try:
                    _correct_page_orientation(page)
                    text_page = page.get_textpage_ocr(
                        language="eng",
                        dpi=200,
                        full=True,
                    )
                    page_text = page.get_text(
                        "text",
                        textpage=text_page,
                    ).strip()
                    ocr_pages.append(page_index + 1)
                except Exception as exc:
                    raise HTTPException(
                        status_code=503,
                        detail=(
                            "OCR is unavailable. Check that Tesseract "
                            "and its English language data are installed."
                        ),
                    ) from exc

            page_texts.append(page_text)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=422,
            detail="Could not read this file",
        ) from exc
    finally:
        document.close()

    extracted_text = "\n\n".join(page_texts).strip()
    truncated = len(extracted_text) > MAX_TEXT_LENGTH
    extracted_text = extracted_text[:MAX_TEXT_LENGTH]

    if ocr_pages and len(ocr_pages) == page_count:
        extraction_method = "ocr"
    elif ocr_pages:
        extraction_method = "mixed"
    else:
        extraction_method = "text"

    return {
        "status": "extracted" if extracted_text else "needs_ocr",
        "page_count": page_count,
        "extraction_method": extraction_method,
        "ocr_pages": ocr_pages,
        "text": extracted_text,
        "truncated": truncated,
    }


def _extract(content: bytes, allowed: tuple[str, ...]) -> dict[str, Any]:
    kind = _sniff_kind(content)
    if kind is None or kind not in allowed:
        if allowed == ("pdf",):
            raise HTTPException(
                status_code=400,
                detail="The uploaded file is not a valid PDF",
            )
        if allowed == ("png", "jpeg"):
            raise HTTPException(
                status_code=400,
                detail="The uploaded file is not a valid PNG or JPEG image",
            )
        raise HTTPException(
            status_code=400,
            detail="Unsupported file. Upload a PDF, JPG or PNG.",
        )
    pdf = content if kind == "pdf" else _image_to_pdf(content, kind)
    return _extract_pdf_bytes(pdf)


def _parsed_response(extraction: dict[str, Any]) -> dict[str, Any]:
    if not extraction["text"]:
        raise HTTPException(
            status_code=422,
            detail="No readable ticket text was found in this file",
        )

    # Ticket text is personal data: log sizes only, never the content.
    logger.info(
        "Ticket extracted: method=%s pages=%s chars=%s",
        extraction["extraction_method"],
        extraction["page_count"],
        len(extraction["text"]),
    )

    return {
        "status": "parsed",
        "page_count": extraction["page_count"],
        "extraction_method": extraction["extraction_method"],
        "ocr_pages": extraction["ocr_pages"],
        "truncated": extraction["truncated"],
        "extracted_text": extraction["text"],
        "ticket": parse_ticket(extraction["text"]),
    }


@router.post("/extract/pdf")
async def extract_pdf(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    if not user:
        raise HTTPException(status_code=401, detail="Authentication required")

    content = await _read_upload(file)
    return await run_in_threadpool(_extract, content, ("pdf",))


@router.post("/extract/image")
async def extract_image(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    if not user:
        raise HTTPException(status_code=401, detail="Authentication required")

    content = await _read_upload(file)
    return await run_in_threadpool(_extract, content, ("png", "jpeg"))


@router.post("/parse/pdf")
async def parse_pdf(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    extraction = await extract_pdf(file, user)
    return _parsed_response(extraction)


@router.post("/parse/image")
async def parse_image(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    extraction = await extract_image(file, user)
    return _parsed_response(extraction)


@router.post("/parse")
async def parse_any(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    """Parse a PDF, PNG or JPEG ticket; the type is read from the file bytes."""
    if not user:
        raise HTTPException(status_code=401, detail="Authentication required")

    content = await _read_upload(file)
    extraction = await run_in_threadpool(_extract, content, ("pdf", "png", "jpeg"))
    return _parsed_response(extraction)
