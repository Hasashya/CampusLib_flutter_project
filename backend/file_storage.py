import hashlib
import logging
import os
import re
from dataclasses import dataclass
from pathlib import Path
from uuid import uuid4

from fastapi import HTTPException, UploadFile, status


logger = logging.getLogger(__name__)
BASE_DIR = Path(__file__).resolve().parent
STORAGE_DIR = Path(
    os.getenv("LIBRARY_STORAGE_DIR", str(BASE_DIR / "storage"))
).expanduser().resolve()
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_PDF_BYTES = 50 * 1024 * 1024
CHUNK_SIZE = 64 * 1024


@dataclass(frozen=True)
class StoredUpload:
    file_id: str
    storage_key: str
    original_filename: str
    media_type: str
    size_bytes: int
    sha256: str


def _validate_file_signature(purpose: str, extension: str, header: bytes) -> str:
    if purpose == "book_pdf":
        if extension != ".pdf" or not header.startswith(b"%PDF-"):
            raise HTTPException(
                status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
                detail="Upload a valid PDF file.",
            )
        return "application/pdf"

    image_types = {
        ".jpg": ("image/jpeg", lambda value: value.startswith(b"\xff\xd8\xff")),
        ".jpeg": ("image/jpeg", lambda value: value.startswith(b"\xff\xd8\xff")),
        ".png": ("image/png", lambda value: value.startswith(b"\x89PNG\r\n\x1a\n")),
        ".webp": (
            "image/webp",
            lambda value: len(value) >= 12
            and value[:4] == b"RIFF"
            and value[8:12] == b"WEBP",
        ),
    }
    image_type = image_types.get(extension)
    if purpose not in ("profile_photo", "book_cover") or image_type is None:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Upload a supported PNG, JPEG, WebP or PDF file.",
        )
    media_type, signature_check = image_type
    if not signature_check(header):
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="The uploaded image does not match its file type.",
        )
    return media_type


def storage_path(storage_key: str) -> Path:
    root = STORAGE_DIR.resolve()
    candidate = (root / storage_key).resolve()
    if candidate == root or root not in candidate.parents:
        raise ValueError("File storage key escapes the configured storage directory.")
    return candidate


async def store_upload(upload: UploadFile, purpose: str) -> StoredUpload:
    if purpose == "book_pdf":
        maximum_size = MAX_PDF_BYTES
        allowed_extensions = {".pdf"}
        folder = "book-pdfs"
    elif purpose in ("profile_photo", "book_cover"):
        maximum_size = MAX_IMAGE_BYTES
        allowed_extensions = {".jpg", ".jpeg", ".png", ".webp"}
        folder = "profile-photos" if purpose == "profile_photo" else "book-covers"
    else:
        raise ValueError(f"Unsupported file purpose: {purpose}")

    filename = Path(upload.filename or "upload").name
    extension = Path(filename).suffix.lower()
    if extension not in allowed_extensions:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="The filename extension is not allowed for this upload.",
        )

    file_id = uuid4().hex
    storage_key = f"{folder}/{file_id}{extension}"
    destination = storage_path(storage_key)
    temporary = destination.with_name(destination.name + ".tmp")
    destination.parent.mkdir(parents=True, exist_ok=True)

    digest = hashlib.sha256()
    size = 0
    header = bytearray()
    completed = False
    try:
        with temporary.open("xb") as output:
            while True:
                chunk = await upload.read(CHUNK_SIZE)
                if not chunk:
                    break
                size += len(chunk)
                if size > maximum_size:
                    raise HTTPException(
                        status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                        detail=f"File exceeds the {maximum_size // (1024 * 1024)} MB limit.",
                    )
                if len(header) < 16:
                    header.extend(chunk[: 16 - len(header)])
                digest.update(chunk)
                output.write(chunk)

        media_type = _validate_file_signature(purpose, extension, bytes(header))
        safe_name = re.sub(r"[^A-Za-z0-9._ -]", "_", filename)[:255] or "upload"
        os.replace(temporary, destination)
        completed = True
        return StoredUpload(
            file_id=file_id,
            storage_key=storage_key,
            original_filename=safe_name,
            media_type=media_type,
            size_bytes=size,
            sha256=digest.hexdigest(),
        )
    finally:
        await upload.close()
        if not completed:
            try:
                temporary.unlink(missing_ok=True)
            except OSError:
                logger.exception("Could not remove failed upload temporary file.")
            try:
                destination.unlink(missing_ok=True)
            except OSError:
                logger.exception("Could not remove failed upload destination file.")


def remove_stored_file(storage_key: str) -> None:
    path = storage_path(storage_key)
    try:
        path.unlink(missing_ok=True)
    except OSError:
        logger.exception("Could not remove stored file %s.", storage_key)
        raise
