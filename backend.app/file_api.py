import logging
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from fastapi.responses import FileResponse
from sqlalchemy.exc import SQLAlchemyError
from sqlmodel import Session, select

from auth import get_current_user, librarian_only
from database import get_session
from file_storage import remove_stored_file, storage_path, store_upload
from models import Book, FileAsset, User
from schemas import FileAssetRead


logger = logging.getLogger(__name__)
router = APIRouter()


def _asset_query(owner_user_id: int | None, book_id: int | None, purpose: str):
    statement = select(FileAsset).where(FileAsset.purpose == purpose)
    if owner_user_id is not None:
        statement = statement.where(FileAsset.owner_user_id == owner_user_id)
    if book_id is not None:
        statement = statement.where(FileAsset.book_id == book_id)
    return statement


async def _replace_asset(
    upload: UploadFile,
    purpose: str,
    session: Session,
    owner_user_id: int | None = None,
    book_id: int | None = None,
) -> FileAsset:
    stored = await store_upload(upload, purpose)
    existing = session.exec(
        _asset_query(owner_user_id, book_id, purpose)
    ).first()

    replacement = FileAsset(
        file_id=stored.file_id,
        owner_user_id=owner_user_id,
        book_id=book_id,
        purpose=purpose,
        storage_key=stored.storage_key,
        original_filename=stored.original_filename,
        media_type=stored.media_type,
        size_bytes=stored.size_bytes,
        sha256=stored.sha256,
    )
    try:
        if existing is not None:
            session.delete(existing)
            session.flush()
        session.add(replacement)
        session.commit()
        session.refresh(replacement)
    except SQLAlchemyError as error:
        session.rollback()
        try:
            remove_stored_file(stored.storage_key)
        except OSError:
            logger.exception("Could not clean up an upload after database failure.")
        logger.exception("Could not save uploaded file metadata.")
        raise HTTPException(
            status_code=500,
            detail="Could not save uploaded file metadata.",
        ) from error

    if existing is not None:
        try:
            remove_stored_file(existing.storage_key)
        except OSError:
            logger.exception(
                "Replaced file metadata was saved but the previous file remains."
            )
    return replacement


def _kind_to_purpose(kind: str) -> str:
    if kind == "cover":
        return "book_cover"
    if kind == "pdf":
        return "book_pdf"
    raise HTTPException(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        detail="File kind must be cover or pdf.",
    )


@router.post(
    "/users/me/profile-photo",
    response_model=FileAssetRead,
    status_code=status.HTTP_201_CREATED,
)
async def upload_profile_photo(
    file: UploadFile = File(...),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    return await _replace_asset(
        file,
        "profile_photo",
        session,
        owner_user_id=current_user.user_id,
    )


@router.delete("/users/me/profile-photo")
def delete_profile_photo(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    asset = session.exec(
        _asset_query(current_user.user_id, None, "profile_photo")
    ).first()
    if asset is None:
        raise HTTPException(status_code=404, detail="Profile photo not found")
    storage_key = asset.storage_key
    session.delete(asset)
    session.commit()
    try:
        remove_stored_file(storage_key)
    except OSError as error:
        raise HTTPException(
            status_code=500,
            detail="Profile photo record was removed, but its file could not be deleted.",
        ) from error
    return {"message": "Profile photo deleted successfully"}


@router.post(
    "/books/{book_id}/files/{kind}",
    response_model=FileAssetRead,
    status_code=status.HTTP_201_CREATED,
)
async def upload_book_file(
    book_id: int,
    kind: str,
    file: UploadFile = File(...),
    session: Session = Depends(get_session),
    staff: User = Depends(librarian_only),
):
    if session.get(Book, book_id) is None:
        raise HTTPException(status_code=404, detail="Book not found")
    return await _replace_asset(
        file,
        _kind_to_purpose(kind),
        session,
        book_id=book_id,
    )


@router.delete("/books/{book_id}/files/{kind}")
def delete_book_file(
    book_id: int,
    kind: str,
    session: Session = Depends(get_session),
    staff: User = Depends(librarian_only),
):
    if session.get(Book, book_id) is None:
        raise HTTPException(status_code=404, detail="Book not found")
    asset = session.exec(
        _asset_query(None, book_id, _kind_to_purpose(kind))
    ).first()
    if asset is None:
        raise HTTPException(status_code=404, detail="Book file not found")
    storage_key = asset.storage_key
    session.delete(asset)
    session.commit()
    try:
        remove_stored_file(storage_key)
    except OSError as error:
        raise HTTPException(
            status_code=500,
            detail="File metadata was removed, but the file could not be deleted.",
        ) from error
    return {"message": "Book file deleted successfully"}


@router.get("/files/{file_id}")
def download_file(
    file_id: str,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    asset = session.get(FileAsset, file_id)
    if asset is None:
        raise HTTPException(status_code=404, detail="File not found")
    if (
        asset.purpose == "profile_photo"
        and asset.owner_user_id != current_user.user_id
    ):
        raise HTTPException(status_code=404, detail="File not found")
    if asset.book_id is not None and session.get(Book, asset.book_id) is None:
        raise HTTPException(status_code=404, detail="File not found")

    try:
        path: Path = storage_path(asset.storage_key)
    except ValueError as error:
        logger.error("Stored file has an invalid storage key.")
        raise HTTPException(status_code=404, detail="File not found") from error
    if not path.is_file():
        logger.error("Stored file metadata points to a missing file.")
        raise HTTPException(status_code=404, detail="File not found")
    return FileResponse(
        path,
        media_type=asset.media_type,
        filename=asset.original_filename,
    )
