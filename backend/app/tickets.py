from io import BytesIO
from typing import Annotated, Any

import pymupdf
from fastapi import APIRouter, Depends, File, HTTPException, UploadFile

from app.core.auth import get_current_user
from app.ticket_parser import parse_ticket

router = APIRouter(prefix="/tickets", tags=["Tickets"])

MAX_FILE_SIZE = 15 * 1024 * 1024
MAX_PAGES = 100
MAX_OCR_PAGES = 10
MAX_TEXT_LENGTH = 200_000
MIN_PAGE_TEXT_LENGTH = 30


@router.post("/extract/pdf")
async def extract_pdf(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    if not user:
        raise HTTPException(status_code=401, detail="Authentication required")

    try:
        content = await file.read(MAX_FILE_SIZE + 1)
    finally:
        await file.close()

    if len(content) > MAX_FILE_SIZE:
        raise HTTPException(
            status_code=413,
            detail="PDF exceeds the 15 MB upload limit",
        )

    if not content.startswith(b"%PDF-"):
        raise HTTPException(
            status_code=400,
            detail="The uploaded file is not a valid PDF",
        )

    try:
        document = pymupdf.open(stream=BytesIO(content), filetype="pdf")

        if document.needs_pass:
            document.close()
            raise HTTPException(
                status_code=422,
                detail="Password-protected PDFs are not supported",
            )

        page_count = document.page_count

        if page_count > MAX_PAGES:
            document.close()
            raise HTTPException(
                status_code=413,
                detail="PDF exceeds the 100-page limit",
            )

        page_texts = []
        ocr_pages = []

        try:
            for page_index, page in enumerate(document):
                page_text = page.get_text("text").strip()

                if len(page_text) < MIN_PAGE_TEXT_LENGTH:
                    if len(ocr_pages) >= MAX_OCR_PAGES:
                        raise HTTPException(
                            status_code=413,
                            detail="OCR is limited to 10 scanned pages per PDF",
                        )

                    try:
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

    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=422,
            detail="Could not read this PDF",
        ) from exc


@router.post("/parse/pdf")
async def parse_pdf(
    file: Annotated[UploadFile, File(...)],
    user: Annotated[dict[str, Any], Depends(get_current_user)],
) -> dict[str, Any]:
    extraction = await extract_pdf(file, user)

    print("TRIPLY RAW TICKET TEXT:", repr(extraction["text"]))

    if not extraction["text"]:
        raise HTTPException(
            status_code=422,
            detail="No readable ticket text was found in this PDF",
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
