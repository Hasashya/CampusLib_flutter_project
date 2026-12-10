

from datetime import datetime, timedelta, timezone
import hashlib
import hmac
import logging
import os
from pathlib import Path
import secrets

from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import OAuth2PasswordRequestForm

from dotenv import load_dotenv
from sqlmodel import Session, select, update

# Load private configuration before authentication reads the JWT secret.
load_dotenv(Path(__file__).with_name(".env"), override=False)

# Database connection
from database import get_session, create_db_and_tables, engine

# Load models before creating tables
import models

from models import (
    Book,
    Borrowing,
    Category,
    FileAsset,
    LibrarianRequest,
    PasswordRecoveryRequest,
    User,
)

# Request and response schemas
from schemas import (
    UserRegister,
    UserLogin,
    PasswordChange,
    UserRead,
    PasswordRecoveryRequestCreate,
    PasswordRecoveryRequestRead,
    PasswordRecoveryRequestReview,
    PasswordRecoveryReset,
    PasswordRecoveryReviewResult,
    TokenResponse,
    CategoryCreate,
    CategoryUpdate,
    CategoryRead,
    BookCreate,
    BookUpdate,
    BookRead,
    BorrowingRead,
    LibrarianRequestCreate,
    LibrarianRequestRead,
    LibrarianRequestReview,
    LibrarianCreate,
    AccountStatusUpdate,
    RoleUpdate,
)

# Authentication functions
from auth import (
    hash_password,
    verify_password,
    create_access_token,
    get_current_user,
    librarian_only,
    admin_only,
    owner_only,
    student_only,
)
from communications import create_notification, router as communications_router
from file_api import router as file_router


logger = logging.getLogger(__name__)
app = FastAPI(
    title="School Library Management System API",
    description="""
    Backend API for the School Library Management System.

    Features:
    - User registration
    - Student and librarian accounts
    - Login and authentication
    - Book management
    - Category management
    - Book borrowing
    - Book returns
    - Borrowing history
    - Overdue borrowing records
    """,
    version="1.0.0",
)


cors_origins = [
    origin.strip()
    for origin in os.getenv(
        "LIBRARY_CORS_ORIGINS",
        "http://127.0.0.1:51624,http://localhost:51624,http://127.0.0.1:54323,http://localhost:54323,http://192.168.159.178:8080"
    ).split(",")
    if origin.strip()
]
cors_origins.append(
    "https://minus-uncertainty-kings-when.trycloudflare.com" 
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins,
    allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)
cors_origins.append(
    "https://minus-uncertainty-kings-when.trycloudflare.com"
)
app.include_router(communications_router)
app.include_router(file_router)


def _as_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def _user_read_payload(session: Session, user: User) -> dict:
    payload = UserRead.model_validate(user).model_dump()
    profile_photo = session.exec(
        select(FileAsset).where(
            FileAsset.owner_user_id == user.user_id,
            FileAsset.purpose == "profile_photo",
        )
    ).first()
    payload["profile_photo_file_id"] = (
        profile_photo.file_id if profile_photo is not None else None
    )
    return payload


def _book_read_payload(session: Session, book: Book) -> dict:
    payload = BookRead.model_validate(book).model_dump()
    assets = session.exec(
        select(FileAsset).where(FileAsset.book_id == book.book_id)
    ).all()
    for asset in assets:
        if asset.purpose == "book_cover":
            payload["cover_file_id"] = asset.file_id
        elif asset.purpose == "book_pdf":
            payload["pdf_file_id"] = asset.file_id
    return payload


def _borrowing_read_payload(session: Session, borrowing: Borrowing) -> dict:
    borrower = session.get(User, borrowing.user_id)
    book = session.get(Book, borrowing.book_id)
    return {
        **borrowing.model_dump(),
        "borrower_name": borrower.full_name if borrower else None,
        "borrower_email": borrower.email if borrower else None,
        "book_title": book.title if book else None,
        "is_overdue": (
            borrowing.returned_date is None
            and _as_utc(borrowing.due_date) < datetime.now(timezone.utc)
        ),
    }


def _librarian_request_read_payload(
    session: Session,
    librarian_request: LibrarianRequest,
) -> dict:
    applicant = session.get(User, librarian_request.user_id)
    return {
        **librarian_request.model_dump(),
        "applicant_full_name": applicant.full_name if applicant else None,
        "applicant_email": applicant.email if applicant else None,
    }


def _password_recovery_token_hash(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def _password_recovery_read_payload(
    session: Session,
    recovery_request: PasswordRecoveryRequest,
) -> dict:
    user = session.get(User, recovery_request.user_id)
    if user is None:
        raise RuntimeError("Password recovery request has no associated account")
    return {
        "request_id": recovery_request.request_id,
        "user_id": recovery_request.user_id,
        "full_name": user.full_name,
        "email": user.email,
        "status": recovery_request.status,
        "requested_at": recovery_request.requested_at,
        "reviewed_at": recovery_request.reviewed_at,
        "reviewed_by_user_id": recovery_request.reviewed_by_user_id,
        "reset_token_expires_at": recovery_request.reset_token_expires_at,
        "completed_at": recovery_request.completed_at,
        "review_note": recovery_request.review_note,
    }


def _notify_active_staff(
    session: Session,
    event_type: str,
    title: str,
    body: str,
    event_key: str,
) -> None:
    staff = session.exec(
        select(User).where(
            User.is_active.is_(True),
            User.role.in_(("librarian", "admin")),
        )
    ).all()
    for user in staff:
        create_notification(
            session,
            user.user_id,
            event_type,
            title,
            body,
            event_key=f"{event_key}:{user.user_id}",
        )


def _notify_active_admins(
    session: Session,
    event_type: str,
    title: str,
    body: str,
    event_key: str,
) -> None:
    admins = session.exec(
        select(User).where(User.is_active.is_(True), User.role == "admin")
    ).all()
    for user in admins:
        create_notification(
            session,
            user.user_id,
            event_type,
            title,
            body,
            event_key=f"{event_key}:{user.user_id}",
        )


# ============================================================
# STARTUP
# CREATE DATABASE TABLES
# ============================================================

@app.on_event("startup")
def startup():
    create_db_and_tables()

    with Session(engine) as session:
        admin_email = os.getenv("LIBRARY_ADMIN_EMAIL", "").strip().lower()
        admin_full_name = os.getenv("LIBRARY_ADMIN_FULL_NAME", "").strip()
        admin_password = os.getenv("LIBRARY_ADMIN_PASSWORD", "")

        if not admin_email or not admin_full_name:
            raise RuntimeError(
                "Set LIBRARY_ADMIN_EMAIL and LIBRARY_ADMIN_FULL_NAME "
                "in backend.app/.env"
            )

        owners = session.exec(
            select(User).where(User.is_owner.is_(True))
        ).all()
        if len(owners) > 1:
            raise RuntimeError(
                "Multiple Owner/Admin accounts exist; refusing to alter accounts"
            )
        if owners:
            owner = owners[0]
            if owner.email.lower() != admin_email:
                raise RuntimeError(
                    "LIBRARY_ADMIN_EMAIL does not match the existing Owner/Admin"
                )
            if owner.role != "admin" or not owner.is_active:
                raise RuntimeError(
                    "The existing Owner/Admin is inactive or has an invalid role"
                )
            return

        existing_account = session.exec(
            select(User).where(User.email == admin_email)
        ).first()
        if existing_account is not None:
            raise RuntimeError(
                "The configured Owner/Admin email already belongs to a "
                "non-owner account; refusing to take over that account"
            )
        if len(admin_password) < 12:
            raise RuntimeError(
                "Set LIBRARY_ADMIN_PASSWORD to a strong password of at least "
                "12 characters in backend.app/.env"
            )

        owner = User(
            full_name=admin_full_name,
            email=admin_email,
            password_hash=hash_password(admin_password),
            role="admin",
            is_active=True,
            is_owner=True,
        )
        session.add(owner)
        session.commit()


@app.get("/")
def home():
    return {
        "message": "Welcome to the School Library Management System API",
        "status": "running",
        "documentation": "/docs"
    }


@app.get("/health")
def health_check():
    return {
        "status": "healthy",
        "message": "School Library API is running"
    }


# ============================================================
# AUTHENTICATION ENDPOINTS
# ============================================================

# ----------------------------
# REGISTER A NEW USER
# ----------------------------

@app.post(
    "/auth/register",
    response_model=UserRead,
    status_code=status.HTTP_201_CREATED
)
def register_user(
    user_data: UserRegister,
    session: Session = Depends(get_session)
):

    email = str(user_data.email).lower().strip()

    # Check if email already exists
    existing_user = session.exec(
        select(User).where(User.email == email)
    ).first()

    if existing_user:
        raise HTTPException(
            status_code=400,
            detail="This email is already registered"
        )

    new_user = User(
        full_name=user_data.full_name,
        email=email,
        password_hash=hash_password(user_data.password),
        role=(
            "librarian_pending"
            if user_data.account_type == "librarian"
            else "student"
        ),
        is_active=True,
        is_owner=False,
    )

    session.add(new_user)
    session.flush()
    if user_data.account_type == "librarian":
        librarian_request = LibrarianRequest(
            user_id=new_user.user_id,
            status="pending",
        )
        session.add(librarian_request)
        session.flush()
        create_notification(
            session,
            new_user.user_id,
            "librarian_request_submitted",
            "Librarian request submitted",
            "Your librarian account is awaiting Owner/Admin approval.",
            event_key=f"librarian_request_submitted:{librarian_request.request_id}",
        )
        _notify_active_admins(
            session,
            "librarian_request_submitted",
            "Librarian request submitted",
            f"{new_user.full_name} requested librarian access.",
            event_key=f"librarian_request_submitted:{librarian_request.request_id}",
        )
    session.commit()
    session.refresh(new_user)

    return _user_read_payload(session, new_user)


@app.post("/auth/password-recovery-requests", status_code=status.HTTP_202_ACCEPTED)
def create_password_recovery_request(
    request_data: PasswordRecoveryRequestCreate,
    session: Session = Depends(get_session),
):
    email = str(request_data.email).lower().strip()
    user = session.exec(select(User).where(User.email == email)).first()
    response = {
        "message": (
            "If the account exists, a password recovery request has been "
            "submitted for Owner/Admin review."
        )
    }
    if user is None or not user.is_active:
        return response

    active_requests = session.exec(
        select(PasswordRecoveryRequest).where(
            PasswordRecoveryRequest.user_id == user.user_id,
            PasswordRecoveryRequest.status.in_(("pending", "approved")),
        )
    ).all()
    now = datetime.now(timezone.utc)
    for existing in active_requests:
        if (
            existing.status == "approved"
            and existing.reset_token_expires_at is not None
            and _as_utc(existing.reset_token_expires_at) <= now
        ):
            existing.status = "expired"
            existing.reset_token_hash = None
            session.add(existing)
        else:
            session.commit()
            return response

    recovery_request = PasswordRecoveryRequest(
        user_id=user.user_id,
        status="pending",
    )
    session.add(recovery_request)
    session.flush()
    _notify_active_admins(
        session,
        "password_recovery_requested",
        "Password recovery request",
        f"{user.full_name} requested help resetting their password.",
        event_key=f"password_recovery_requested:{recovery_request.request_id}",
    )
    session.commit()
    return response


@app.post("/auth/reset-password")
def reset_password(
    reset_data: PasswordRecoveryReset,
    session: Session = Depends(get_session),
):
    email = str(reset_data.email).lower().strip()
    user = session.exec(select(User).where(User.email == email)).first()
    if user is None or not user.is_active:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The recovery authorization is invalid or expired.",
        )

    token_hash = _password_recovery_token_hash(reset_data.reset_token)
    approved_requests = session.exec(
        select(PasswordRecoveryRequest).where(
            PasswordRecoveryRequest.user_id == user.user_id,
            PasswordRecoveryRequest.status == "approved",
            PasswordRecoveryRequest.reset_token_hash.is_not(None),
        )
    ).all()
    recovery_request = next(
        (
            request
            for request in approved_requests
            if hmac.compare_digest(request.reset_token_hash or "", token_hash)
        ),
        None,
    )
    if recovery_request is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The recovery authorization is invalid or expired.",
        )

    now = datetime.now(timezone.utc)
    expires_at = recovery_request.reset_token_expires_at
    if expires_at is None or _as_utc(expires_at) <= now:
        recovery_request.status = "expired"
        recovery_request.reset_token_hash = None
        session.add(recovery_request)
        session.commit()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The recovery authorization is invalid or expired.",
        )

    result = session.exec(
        update(PasswordRecoveryRequest)
        .where(
            PasswordRecoveryRequest.request_id == recovery_request.request_id,
            PasswordRecoveryRequest.status == "approved",
            PasswordRecoveryRequest.reset_token_hash == token_hash,
            PasswordRecoveryRequest.reset_token_expires_at > now,
        )
        .values(
            status="completed",
            reset_token_hash=None,
            completed_at=now,
        )
    )
    if result.rowcount != 1:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The recovery authorization is invalid or expired.",
        )

    user.password_hash = hash_password(reset_data.new_password)
    session.add(user)
    other_requests = session.exec(
        select(PasswordRecoveryRequest).where(
            PasswordRecoveryRequest.user_id == user.user_id,
            PasswordRecoveryRequest.status.in_(("pending", "approved")),
            PasswordRecoveryRequest.request_id != recovery_request.request_id,
        )
    ).all()
    for other in other_requests:
        other.status = "cancelled"
        other.reset_token_hash = None
        session.add(other)
    create_notification(
        session,
        user.user_id,
        "password_reset_completed",
        "Password reset completed",
        "Your password was changed using an Owner/Admin-authorized recovery request.",
        event_key=f"password_reset_completed:{recovery_request.request_id}",
    )
    session.commit()
    return {"message": "Password reset successfully"}


# ----------------------------
# LOGIN USING JSON
# ----------------------------

@app.post("/auth/login", response_model=TokenResponse)
def login_user(
    login_data: UserLogin,
    session: Session = Depends(get_session)
):

    email = str(login_data.email).lower().strip()

    user = session.exec(
        select(User).where(User.email == email)
    ).first()

    # Check account
    if user is None:
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

    if not user.is_active:
        raise HTTPException(
            status_code=401,
            detail="This account is deactivated",
        )

    # Check password
    if not verify_password(
        login_data.password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

    if user.role == "librarian_pending":
        librarian_request = session.exec(
            select(LibrarianRequest).where(
                LibrarianRequest.user_id == user.user_id
            )
        ).first()
        detail = (
            "Your librarian access request is awaiting Owner/Admin approval."
            if librarian_request is None or librarian_request.status == "pending"
            else "Your librarian access request was not approved."
        )
        raise HTTPException(status_code=403, detail=detail)

    # Create access token
    access_token = create_access_token(
        user_id=user.user_id,
        role=user.role
    )

    return TokenResponse(
        access_token=access_token,
        token_type="bearer",
        user=_user_read_payload(session, user),
    )


# ----------------------------
# LOGIN USING SWAGGER OAUTH2
# ----------------------------
# This endpoint allows you to use the Authorize button
# inside Swagger documentation (/docs).
#
# Username = user's email
# Password = user's password
# ----------------------------

@app.post("/auth/token")
def swagger_login(
    form_data: OAuth2PasswordRequestForm = Depends(),
    session: Session = Depends(get_session)
):

    email = form_data.username.lower().strip()

    user = session.exec(
        select(User).where(User.email == email)
    ).first()

    if user is None:
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

    if not user.is_active:
        raise HTTPException(
            status_code=401,
            detail="This account is deactivated",
        )

    if not verify_password(
        form_data.password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

    if user.role == "librarian_pending":
        librarian_request = session.exec(
            select(LibrarianRequest).where(
                LibrarianRequest.user_id == user.user_id
            )
        ).first()
        detail = (
            "Your librarian access request is awaiting Owner/Admin approval."
            if librarian_request is None or librarian_request.status == "pending"
            else "Your librarian access request was not approved."
        )
        raise HTTPException(status_code=403, detail=detail)

    access_token = create_access_token(
        user_id=user.user_id,
        role=user.role
    )

    return {
        "access_token": access_token,
        "token_type": "bearer"
    }


# ----------------------------
# GET CURRENT LOGGED-IN USER
# ----------------------------

@app.get("/auth/me", response_model=UserRead)
def get_my_account(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user)
):
    return _user_read_payload(session, current_user)


@app.post("/auth/change-password")
def change_my_password(
    password_data: PasswordChange,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    if not verify_password(
        password_data.current_password,
        current_user.password_hash,
    ):
        raise HTTPException(
            status_code=400,
            detail="Current password is incorrect",
        )
    if len(password_data.new_password) < 12:
        raise HTTPException(
            status_code=400,
            detail="New password must contain at least 12 characters",
        )

    current_user.password_hash = hash_password(password_data.new_password)
    session.add(current_user)
    session.commit()
    return {"message": "Password changed successfully"}


# ============================================================
# USERS ENDPOINTS
# ADMIN ONLY
# ============================================================

@app.get("/users", response_model=list[UserRead])
def get_all_users(
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only)
):

    users = session.exec(
        select(User).order_by(User.user_id)
    ).all()

    return users


@app.get("/users/{user_id}", response_model=UserRead)
def get_user_by_id(
    user_id: int,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only)
):

    user = session.get(User, user_id)

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="User not found"
        )

    return user


@app.get(
    "/admin/password-recovery-requests",
    response_model=list[PasswordRecoveryRequestRead],
)
def get_password_recovery_requests(
    status_filter: str | None = None,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    allowed_statuses = {
        "pending",
        "approved",
        "rejected",
        "completed",
        "expired",
        "cancelled",
    }
    statement = select(PasswordRecoveryRequest).order_by(
        PasswordRecoveryRequest.requested_at.desc()
    )
    if status_filter is not None:
        if status_filter not in allowed_statuses:
            raise HTTPException(
                status_code=400,
                detail="Invalid password recovery request status",
            )
        statement = statement.where(
            PasswordRecoveryRequest.status == status_filter
        )
    return [
        _password_recovery_read_payload(session, recovery_request)
        for recovery_request in session.exec(statement).all()
    ]


@app.post(
    "/admin/password-recovery-requests/{request_id}/approve",
    response_model=PasswordRecoveryReviewResult,
)
def approve_password_recovery_request(
    request_id: int,
    review_data: PasswordRecoveryRequestReview,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    recovery_request = session.get(PasswordRecoveryRequest, request_id)
    if recovery_request is None:
        raise HTTPException(
            status_code=404,
            detail="Password recovery request not found",
        )
    if recovery_request.status != "pending":
        raise HTTPException(
            status_code=409,
            detail="Only a pending password recovery request can be approved",
        )

    user = session.get(User, recovery_request.user_id)
    if user is None or not user.is_active:
        raise HTTPException(
            status_code=400,
            detail="The account is unavailable for password recovery",
        )

    reset_token = secrets.token_urlsafe(32)
    recovery_request.status = "approved"
    recovery_request.reviewed_at = datetime.now(timezone.utc)
    recovery_request.reviewed_by_user_id = admin.user_id
    recovery_request.review_note = review_data.review_note
    recovery_request.reset_token_hash = _password_recovery_token_hash(reset_token)
    recovery_request.reset_token_expires_at = (
        datetime.now(timezone.utc) + timedelta(minutes=30)
    )
    session.add(recovery_request)
    create_notification(
        session,
        user.user_id,
        "password_recovery_approved",
        "Password recovery authorized",
        "Your Owner/Admin approved the request. Contact them to receive your one-time reset token.",
        event_key=f"password_recovery_approved:{request_id}",
    )
    session.commit()
    session.refresh(recovery_request)

    result = _password_recovery_read_payload(session, recovery_request)
    result["reset_token"] = reset_token
    return result


@app.post(
    "/admin/password-recovery-requests/{request_id}/reject",
    response_model=PasswordRecoveryRequestRead,
)
def reject_password_recovery_request(
    request_id: int,
    review_data: PasswordRecoveryRequestReview,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    recovery_request = session.get(PasswordRecoveryRequest, request_id)
    if recovery_request is None:
        raise HTTPException(
            status_code=404,
            detail="Password recovery request not found",
        )
    if recovery_request.status != "pending":
        raise HTTPException(
            status_code=409,
            detail="Only a pending password recovery request can be rejected",
        )

    user = session.get(User, recovery_request.user_id)
    recovery_request.status = "rejected"
    recovery_request.reviewed_at = datetime.now(timezone.utc)
    recovery_request.reviewed_by_user_id = admin.user_id
    recovery_request.review_note = review_data.review_note
    session.add(recovery_request)
    if user is not None:
        create_notification(
            session,
            user.user_id,
            "password_recovery_rejected",
            "Password recovery request not approved",
            review_data.review_note
            or "Your Owner/Admin did not approve this recovery request.",
            event_key=f"password_recovery_rejected:{request_id}",
        )
    session.commit()
    session.refresh(recovery_request)
    return _password_recovery_read_payload(session, recovery_request)


# ============================================================
# LIBRARIAN REQUESTS AND ACCOUNT MANAGEMENT
# ADMIN ONLY
# ============================================================

@app.post("/librarian/request", response_model=LibrarianRequestRead)
def request_librarian_access(
    request_data: LibrarianRequestCreate,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    if current_user.role != "librarian_pending":
        raise HTTPException(
            status_code=400,
            detail="Register with the Librarian account type to request access.",
        )

    existing_request = session.exec(
        select(LibrarianRequest).where(
            LibrarianRequest.user_id == current_user.user_id
        )
    ).first()

    if existing_request is not None:
        if existing_request.status == "pending":
            raise HTTPException(
                status_code=409,
                detail="A pending librarian access request already exists",
            )
        if existing_request.status == "approved":
            raise HTTPException(
                status_code=400,
                detail="Librarian access is already approved",
            )

        existing_request.status = "pending"
        existing_request.requested_at = datetime.now(timezone.utc)
        existing_request.reviewed_at = None
        existing_request.reviewed_by_user_id = None
        existing_request.applicant_note = request_data.note
        existing_request.review_note = None
        session.add(existing_request)
        create_notification(
            session,
            current_user.user_id,
            "librarian_request_submitted",
            "Librarian request submitted",
            "Your librarian access request is awaiting review.",
            event_key=f"librarian_request_submitted:{existing_request.request_id}:{existing_request.requested_at.isoformat()}",
        )
        _notify_active_admins(
            session,
            "librarian_request_submitted",
            "Librarian request submitted",
            f"{current_user.full_name} requested librarian access.",
            event_key=(
                f"librarian_request_submitted:{existing_request.request_id}:"
                f"{existing_request.requested_at.isoformat()}"
            ),
        )
        session.commit()
        session.refresh(existing_request)
        return _librarian_request_read_payload(session, existing_request)

    librarian_request = LibrarianRequest(
        user_id=current_user.user_id,
        status="pending",
        applicant_note=request_data.note,
    )
    session.add(librarian_request)
    session.flush()
    create_notification(
        session,
        current_user.user_id,
        "librarian_request_submitted",
        "Librarian request submitted",
        "Your librarian access request is awaiting review.",
        event_key=f"librarian_request_submitted:{librarian_request.request_id}:{datetime.now(timezone.utc).isoformat()}",
    )
    _notify_active_admins(
        session,
        "librarian_request_submitted",
        "Librarian request submitted",
        f"{current_user.full_name} requested librarian access.",
        event_key=(
            f"librarian_request_submitted:{librarian_request.request_id}:"
            f"{librarian_request.requested_at.isoformat()}"
        ),
    )
    session.commit()
    session.refresh(librarian_request)
    return _librarian_request_read_payload(session, librarian_request)


@app.get("/admin/librarian-requests", response_model=list[LibrarianRequestRead])
def get_librarian_requests(
    status_filter: str | None = None,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    statement = select(LibrarianRequest).order_by(
        LibrarianRequest.requested_at.desc()
    )
    if status_filter is not None:
        if status_filter not in ("pending", "approved", "rejected"):
            raise HTTPException(
                status_code=400,
                detail="Status must be pending, approved or rejected",
            )
        statement = statement.where(
            LibrarianRequest.status == status_filter
        )
    return [
        _librarian_request_read_payload(session, request)
        for request in session.exec(statement).all()
    ]


@app.post(
    "/admin/librarian-requests/{request_id}/approve",
    response_model=LibrarianRequestRead,
)
def approve_librarian_request(
    request_id: int,
    review_data: LibrarianRequestReview,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    librarian_request = session.get(LibrarianRequest, request_id)
    if librarian_request is None:
        raise HTTPException(status_code=404, detail="Librarian request not found")
    if librarian_request.status == "approved":
        return _librarian_request_read_payload(session, librarian_request)
    if librarian_request.status != "pending":
        raise HTTPException(
            status_code=400,
            detail="Only a pending librarian request can be approved",
        )

    applicant = session.get(User, librarian_request.user_id)
    if applicant is None:
        raise HTTPException(status_code=404, detail="Applicant account not found")
    if not applicant.is_active:
        raise HTTPException(
            status_code=400,
            detail="A deactivated applicant cannot be approved",
        )

    applicant.role = "librarian"
    librarian_request.status = "approved"
    librarian_request.reviewed_at = datetime.now(timezone.utc)
    librarian_request.reviewed_by_user_id = admin.user_id
    librarian_request.review_note = review_data.review_note

    session.add(applicant)
    session.add(librarian_request)
    create_notification(
        session,
        applicant.user_id,
        "librarian_request_approved",
        "Librarian access approved",
        "Your account now has librarian access.",
        event_key=f"librarian_request_approved:{librarian_request.request_id}",
    )
    session.commit()
    session.refresh(librarian_request)
    return _librarian_request_read_payload(session, librarian_request)


@app.post(
    "/admin/librarian-requests/{request_id}/reject",
    response_model=LibrarianRequestRead,
)
def reject_librarian_request(
    request_id: int,
    review_data: LibrarianRequestReview,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    librarian_request = session.get(LibrarianRequest, request_id)
    if librarian_request is None:
        raise HTTPException(status_code=404, detail="Librarian request not found")
    if librarian_request.status != "pending":
        raise HTTPException(
            status_code=400,
            detail="Only a pending librarian request can be rejected",
        )

    applicant = session.get(User, librarian_request.user_id)
    if applicant is not None and applicant.role != "librarian_pending":
        applicant.role = "student"
        session.add(applicant)

    librarian_request.status = "rejected"
    librarian_request.reviewed_at = datetime.now(timezone.utc)
    librarian_request.reviewed_by_user_id = admin.user_id
    librarian_request.review_note = review_data.review_note

    session.add(librarian_request)
    if applicant is not None:
        create_notification(
            session,
            applicant.user_id,
            "librarian_request_rejected",
            "Librarian access request not approved",
            review_data.review_note or "Your librarian access request was not approved.",
            event_key=f"librarian_request_rejected:{librarian_request.request_id}",
        )
    session.commit()
    session.refresh(librarian_request)
    return _librarian_request_read_payload(session, librarian_request)


@app.post(
    "/admin/librarians",
    response_model=UserRead,
    status_code=status.HTTP_201_CREATED,
)
def create_librarian_account(
    librarian_data: LibrarianCreate,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    email = str(librarian_data.email).lower().strip()
    existing_user = session.exec(
        select(User).where(User.email == email)
    ).first()
    if existing_user:
        raise HTTPException(status_code=400, detail="This email is already registered")

    librarian = User(
        full_name=librarian_data.full_name,
        email=email,
        password_hash=hash_password(librarian_data.password),
        role="librarian",
        is_active=True,
        is_owner=False,
    )
    session.add(librarian)
    session.commit()
    session.refresh(librarian)
    return librarian


@app.patch("/admin/users/{user_id}/activate", response_model=UserRead)
def activate_user(
    user_id: int,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    was_active = user.is_active
    user.is_active = True
    session.add(user)
    if not was_active:
        create_notification(
            session,
            user.user_id,
            "account_activated",
            "Account activated",
            "Your library account has been activated.",
            event_key=f"account_activated:{user.user_id}:{datetime.now(timezone.utc).isoformat()}",
        )
    session.commit()
    session.refresh(user)
    return user


@app.patch("/admin/users/{user_id}/deactivate", response_model=UserRead)
def deactivate_user(
    user_id: int,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    if user.is_owner:
        raise HTTPException(
            status_code=400,
            detail="The owner account cannot be deactivated",
        )

    if user.role == "admin":
        active_admin_count = len(session.exec(
            select(User).where(
                User.role == "admin",
                User.is_active == True,
            )
        ).all())
        if active_admin_count <= 1:
            raise HTTPException(
                status_code=400,
                detail="Cannot deactivate the last active Admin account",
            )

    user.is_active = False
    session.add(user)
    create_notification(
        session,
        user.user_id,
        "account_deactivated",
        "Account deactivated",
        "Your library account has been deactivated.",
        event_key=f"account_deactivated:{user.user_id}:{datetime.now(timezone.utc).isoformat()}",
    )
    session.commit()
    session.refresh(user)
    return user


@app.patch("/admin/users/{user_id}/role", response_model=UserRead)
def change_user_role(
    user_id: int,
    role_data: RoleUpdate,
    session: Session = Depends(get_session),
    admin: User = Depends(admin_only),
):
    if role_data.role not in ("student", "librarian", "admin"):
        raise HTTPException(
            status_code=400,
            detail="Role must be student, librarian or admin",
        )
    if role_data.role == "admin" and not admin.is_owner:
        raise HTTPException(
            status_code=403,
            detail="Only the initial Owner can grant Admin privileges.",
        )

    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    if user.is_owner:
        raise HTTPException(
            status_code=400,
            detail="The owner account role cannot be changed",
        )

    if user.role == "admin" and role_data.role != "admin":
        active_admin_count = len(session.exec(
            select(User).where(
                User.role == "admin",
                User.is_active == True,
            )
        ).all())
        if active_admin_count <= 1:
            raise HTTPException(
                status_code=400,
                detail="Cannot demote the last active Admin account",
            )

    user.role = role_data.role
    session.add(user)
    session.commit()
    session.refresh(user)
    return user


# ============================================================
# CATEGORY ENDPOINTS
# ============================================================

# ----------------------------
# CREATE CATEGORY
# LIBRARIAN ONLY
# ----------------------------

@app.post(
    "/categories",
    response_model=CategoryRead,
    status_code=status.HTTP_201_CREATED
)
def create_category(
    category_data: CategoryCreate,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    category_name = category_data.category_name.strip()

    if not category_name:
        raise HTTPException(
            status_code=400,
            detail="Category name cannot be empty"
        )

    existing_category = session.exec(
        select(Category).where(
            Category.category_name == category_name
        )
    ).first()

    if existing_category:
        raise HTTPException(
            status_code=400,
            detail="Category already exists"
        )

    new_category = Category(
        category_name=category_name,
        description=category_data.description
    )

    session.add(new_category)
    session.commit()
    session.refresh(new_category)

    return new_category


# ----------------------------
# GET ALL CATEGORIES
# ----------------------------

@app.get("/categories", response_model=list[CategoryRead])
def get_all_categories(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):

    categories = session.exec(
        select(Category).order_by(Category.category_name)
    ).all()

    return categories



@app.get("/categories/{category_id}", response_model=CategoryRead)
def get_category(
    category_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):

    category = session.get(Category, category_id)

    if category is None:
        raise HTTPException(
            status_code=404,
            detail="Category not found"
        )

    return category


# ----------------------------
# UPDATE CATEGORY
# LIBRARIAN ONLY
# ----------------------------

@app.put("/categories/{category_id}", response_model=CategoryRead)
def update_category(
    category_id: int,
    category_data: CategoryUpdate,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    category = session.get(Category, category_id)

    if category is None:
        raise HTTPException(
            status_code=404,
            detail="Category not found"
        )

    update_data = category_data.model_dump(exclude_unset=True)

    if "category_name" in update_data:

        new_name = update_data["category_name"]

        if new_name is not None:
            new_name = new_name.strip()

            if not new_name:
                raise HTTPException(
                    status_code=400,
                    detail="Category name cannot be empty"
                )

            existing_category = session.exec(
                select(Category).where(
                    Category.category_name == new_name,
                    Category.category_id != category_id
                )
            ).first()

            if existing_category:
                raise HTTPException(
                    status_code=400,
                    detail="Another category already uses this name"
                )

            update_data["category_name"] = new_name

    for key, value in update_data.items():
        setattr(category, key, value)

    session.add(category)
    session.commit()
    session.refresh(category)

    return category


# ----------------------------
# DELETE CATEGORY
# LIBRARIAN ONLY
# ----------------------------

@app.delete("/categories/{category_id}")
def delete_category(
    category_id: int,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    category = session.get(Category, category_id)

    if category is None:
        raise HTTPException(
            status_code=404,
            detail="Category not found"
        )

    # Prevent deleting a category that still contains books
    books_in_category = session.exec(
        select(Book).where(Book.category_id == category_id)
    ).first()

    if books_in_category:
        raise HTTPException(
            status_code=400,
            detail="Cannot delete category while books belong to it"
        )

    session.delete(category)
    session.commit()

    return {
        "message": "Category deleted successfully"
    }


# ============================================================
# BOOK ENDPOINTS
# ============================================================

# ----------------------------
# CREATE BOOK
# LIBRARIAN ONLY
# ----------------------------

@app.post(
    "/books",
    response_model=BookRead,
    status_code=status.HTTP_201_CREATED
)
def create_book(
    book_data: BookCreate,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    # Check category
    category = session.get(Category, book_data.category_id)

    if category is None:
        raise HTTPException(
            status_code=404,
            detail="Category not found"
        )

    # Validate quantity
    if book_data.quantity < 1:
        raise HTTPException(
            status_code=400,
            detail="Book quantity must be at least 1"
        )

    # Check ISBN if provided
    if book_data.isbn:
        existing_isbn = session.exec(
            select(Book).where(Book.isbn == book_data.isbn)
        ).first()

        if existing_isbn:
            raise HTTPException(
                status_code=400,
                detail="A book with this ISBN already exists"
            )

    new_book = Book(
        category_id=book_data.category_id,
        title=book_data.title,
        author=book_data.author,
        isbn=book_data.isbn,
        description=book_data.description,
        quantity=book_data.quantity,
        available_quantity=book_data.quantity
    )

    session.add(new_book)
    session.commit()
    session.refresh(new_book)

    return _book_read_payload(session, new_book)



@app.get("/books", response_model=list[BookRead])
def get_all_books(
    q: str | None = None,
    category_id: int | None = None,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):

    statement = select(Book)

    # Search title, author or ISBN
    if q and q.strip():

        search_text = f"%{q.strip()}%"

        statement = statement.where(
            (Book.title.ilike(search_text))
            | (Book.author.ilike(search_text))
            | (Book.isbn.ilike(search_text))
            | (Book.description.ilike(search_text))
            | (
                select(Category.category_id)
                .where(
                    Category.category_id == Book.category_id,
                    Category.category_name.ilike(search_text),
                )
                .exists()
            )
        )

    # Filter by category
    if category_id is not None:
        statement = statement.where(
            Book.category_id == category_id
        )

    statement = statement.order_by(Book.title)

    books = session.exec(statement).all()

    return [_book_read_payload(session, book) for book in books]


@app.get("/books/available", response_model=list[BookRead])
def get_available_books(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    books = session.exec(
        select(Book).where(Book.available_quantity > 0).order_by(Book.title)
    ).all()
    return [_book_read_payload(session, book) for book in books]


@app.get("/books/{book_id}", response_model=BookRead)
def get_book(
    book_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):

    book = session.get(Book, book_id)

    if book is None:
        raise HTTPException(
            status_code=404,
            detail="Book not found"
        )

    return _book_read_payload(session, book)


@app.put("/books/{book_id}", response_model=BookRead)
def update_book(
    book_id: int,
    book_data: BookUpdate,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    book = session.get(Book, book_id)

    if book is None:
        raise HTTPException(
            status_code=404,
            detail="Book not found"
        )

    update_data = book_data.model_dump(exclude_unset=True)

    # Check category if being changed
    if "category_id" in update_data:

        new_category_id = update_data["category_id"]

        if new_category_id is not None:
            category = session.get(Category, new_category_id)

            if category is None:
                raise HTTPException(
                    status_code=404,
                    detail="Category not found"
                )

    # Check quantity if being changed
    if "quantity" in update_data:

        new_quantity = update_data["quantity"]

        if new_quantity is not None and new_quantity < 1:
            raise HTTPException(
                status_code=400,
                detail="Book quantity must be at least 1"
            )

        # Copies currently borrowed cannot be removed from inventory
        borrowed_copies = book.quantity - book.available_quantity

        if new_quantity is not None and new_quantity < borrowed_copies:
            raise HTTPException(
                status_code=400,
                detail=f"Cannot reduce quantity below {borrowed_copies} borrowed copies"
            )

        if new_quantity is not None:
            update_data["available_quantity"] = (
                new_quantity - borrowed_copies
            )

    # Check ISBN uniqueness if being changed
    if "isbn" in update_data and update_data["isbn"]:

        existing_isbn = session.exec(
            select(Book).where(
                Book.isbn == update_data["isbn"],
                Book.book_id != book_id
            )
        ).first()

        if existing_isbn:
            raise HTTPException(
                status_code=400,
                detail="Another book already uses this ISBN"
            )

    # Update fields
    for key, value in update_data.items():
        setattr(book, key, value)

    session.add(book)
    session.commit()
    session.refresh(book)

    return _book_read_payload(session, book)


# ----------------------------
# DELETE BOOK
# LIBRARIAN ONLY
# ----------------------------

@app.delete("/books/{book_id}")
def delete_book(
    book_id: int,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    book = session.get(Book, book_id)

    if book is None:
        raise HTTPException(
            status_code=404,
            detail="Book not found"
        )

    # Keep borrowing history safe
    borrowing_records = session.exec(
        select(Borrowing).where(Borrowing.book_id == book_id)
    ).first()

    if borrowing_records:
        raise HTTPException(
            status_code=400,
            detail="Cannot delete a book that has borrowing history"
        )

    assets = session.exec(
        select(FileAsset).where(FileAsset.book_id == book_id)
    ).all()
    storage_keys = [asset.storage_key for asset in assets]
    for asset in assets:
        session.delete(asset)
    session.delete(book)
    session.commit()

    from file_storage import remove_stored_file

    for storage_key in storage_keys:
        try:
            remove_stored_file(storage_key)
        except OSError:
            logger.exception(
                "Book was deleted but a related file could not be removed."
            )

    return {
        "message": "Book deleted successfully"
    }


# ============================================================
# BORROWING ENDPOINTS
# ============================================================

# ----------------------------
# BORROW A BOOK
# LOGGED-IN USER
# ----------------------------

@app.post(
    "/borrowings/borrow/{book_id}",
    response_model=BorrowingRead,
    status_code=status.HTTP_201_CREATED
)
def borrow_book(
    book_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(student_only)
):

    book = session.get(Book, book_id)

    if book is None:
        raise HTTPException(
            status_code=404,
            detail="Book not found"
        )

    stock_update = session.exec(
        update(Book)
        .where(
            Book.book_id == book_id,
            Book.available_quantity > 0,
        )
        .values(available_quantity=Book.available_quantity - 1)
    )
    if stock_update.rowcount != 1:
        session.rollback()
        raise HTTPException(
            status_code=400,
            detail="This book is currently unavailable",
        )

    active_borrowing = session.exec(
        select(Borrowing).where(
            Borrowing.user_id == current_user.user_id,
            Borrowing.book_id == book_id,
            Borrowing.returned_date.is_(None),
        )
    ).first()

    if active_borrowing:
        session.rollback()
        raise HTTPException(
            status_code=400,
            detail="You already have an active borrowing record for this book"
        )

    borrowing_date = datetime.now(timezone.utc)
    due_date = borrowing_date + timedelta(days=14)

    new_borrowing = Borrowing(
        user_id=current_user.user_id,
        book_id=book_id,
        borrowing_date=borrowing_date,
        due_date=due_date,
        status="Borrowed"
    )

    session.add(new_borrowing)
    session.flush()
    create_notification(
        session,
        current_user.user_id,
        "new_borrowing",
        "Borrowing confirmed",
        f"{book.title} is due on {due_date.date().isoformat()}.",
        event_key=f"new_borrowing:{new_borrowing.borrowing_id}:{current_user.user_id}",
    )
    _notify_active_staff(
        session,
        "new_borrowing",
        "New borrowing",
        f"{current_user.full_name} borrowed {book.title}.",
        event_key=f"new_borrowing:{new_borrowing.borrowing_id}",
    )
    session.commit()
    session.refresh(new_borrowing)

    return _borrowing_read_payload(session, new_borrowing)


# ----------------------------
# GET MY BORROWINGS
# LOGGED-IN USER
# ----------------------------

@app.get("/borrowings/my", response_model=list[BorrowingRead])
def get_my_borrowings(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user)
):

    borrowings = session.exec(
        select(Borrowing).where(
            Borrowing.user_id == current_user.user_id
        ).order_by(Borrowing.borrowing_date.desc())
    ).all()

    return [
        _borrowing_read_payload(session, borrowing)
        for borrowing in borrowings
    ]


@app.get("/borrowings", response_model=list[BorrowingRead])
def get_all_borrowings(
    status_filter: str | None = None,
    session: Session = Depends(get_session),
    staff: User = Depends(librarian_only),
):
    statement = select(Borrowing).order_by(Borrowing.borrowing_date.desc())
    now = datetime.now(timezone.utc)
    if status_filter is not None:
        normalized_status = status_filter.lower()
        if normalized_status not in ("borrowed", "returned", "overdue"):
            raise HTTPException(
                status_code=400,
                detail="Status must be borrowed, returned or overdue",
            )
        if normalized_status == "returned":
            statement = statement.where(Borrowing.returned_date != None)
        elif normalized_status == "borrowed":
            statement = statement.where(
                Borrowing.returned_date == None,
                Borrowing.due_date >= now,
            )
        else:
            statement = statement.where(
                Borrowing.returned_date == None,
                Borrowing.due_date < now,
            )

    borrowings = session.exec(statement).all()
    return [
        _borrowing_read_payload(session, borrowing)
        for borrowing in borrowings
    ]


@app.post("/borrowings/{borrowing_id}/return", response_model=BorrowingRead)
def return_borrowed_book(
    borrowing_id: int,
    session: Session = Depends(get_session),
    staff: User = Depends(librarian_only),
):
    borrowing = session.get(Borrowing, borrowing_id)
    if borrowing is None:
        raise HTTPException(status_code=404, detail="Borrowing record not found")
    if borrowing.returned_date is not None:
        raise HTTPException(
            status_code=400,
            detail="This borrowing record is already returned",
        )

    book = session.get(Book, borrowing.book_id)
    if book is None:
        raise HTTPException(status_code=404, detail="Borrowed book not found")

    returned_at = datetime.now(timezone.utc)
    return_update = session.exec(
        update(Borrowing)
        .where(
            Borrowing.borrowing_id == borrowing_id,
            Borrowing.returned_date.is_(None),
        )
        .values(returned_date=returned_at, status="Returned")
    )
    if return_update.rowcount != 1:
        session.rollback()
        raise HTTPException(
            status_code=400,
            detail="This borrowing record is already returned.",
        )
    stock_update = session.exec(
        update(Book)
        .where(
            Book.book_id == book.book_id,
            Book.available_quantity < Book.quantity,
        )
        .values(available_quantity=Book.available_quantity + 1)
    )
    if stock_update.rowcount != 1:
        session.rollback()
        raise HTTPException(
            status_code=409,
            detail="Book inventory is inconsistent; return was not recorded.",
        )
    create_notification(
        session,
        borrowing.user_id,
        "book_returned",
        "Book returned",
        f"{book.title} has been marked as returned.",
        event_key=f"book_returned:{borrowing_id}:{borrowing.user_id}",
    )
    _notify_active_staff(
        session,
        "book_returned",
        "Book returned",
        f"{book.title} was returned by {borrower.full_name if (borrower := session.get(User, borrowing.user_id)) else 'a borrower'}.",
        event_key=f"book_returned:{borrowing_id}",
    )
    session.commit()
    session.refresh(borrowing)
    return _borrowing_read_payload(session, borrowing)


