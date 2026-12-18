# ==========================================================
# SCHOOL LIBRARY MANAGEMENT SYSTEM
# DATABASE MODELS
# SQLModel + SQLite
# ==========================================================

from datetime import datetime, timezone
from typing import Optional

from sqlalchemy import UniqueConstraint
from sqlmodel import SQLModel, Field


# ==========================================================
# TABLE 1: USERS
# ==========================================================

class User(SQLModel, table=True):

    __tablename__ = "users"

    user_id: Optional[int] = Field(
        default=None,
        primary_key=True
    )

    full_name: str

    email: str = Field(
        unique=True,
        index=True
    )

    password_hash: str

    role: str = Field(
        default="student"
    )

    is_active: bool = Field(
        default=True
    )

    is_owner: bool = Field(
        default=False
    )

    created_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )


# ==========================================================
# TABLE 2: LIBRARIAN ACCESS REQUESTS
# ==========================================================

class LibrarianRequest(SQLModel, table=True):

    __tablename__ = "librarian_requests"

    request_id: Optional[int] = Field(
        default=None,
        primary_key=True
    )

    user_id: int = Field(
        foreign_key="users.user_id",
        unique=True,
        index=True
    )

    status: str = Field(
        default="pending"
    )

    requested_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )

    reviewed_at: Optional[datetime] = Field(
        default=None
    )

    reviewed_by_user_id: Optional[int] = Field(
        default=None,
        foreign_key="users.user_id"
    )

    review_note: Optional[str] = Field(
        default=None
    )

    applicant_note: Optional[str] = Field(
        default=None
    )


class PasswordRecoveryRequest(SQLModel, table=True):
    __tablename__ = "password_recovery_requests"

    request_id: Optional[int] = Field(default=None, primary_key=True)
    user_id: int = Field(foreign_key="users.user_id", index=True)
    status: str = Field(default="pending")
    requested_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )
    reviewed_at: Optional[datetime] = Field(default=None)
    reviewed_by_user_id: Optional[int] = Field(
        default=None,
        foreign_key="users.user_id",
    )
    review_note: Optional[str] = Field(default=None)
    reset_token_hash: Optional[str] = Field(default=None)
    reset_token_expires_at: Optional[datetime] = Field(default=None)
    completed_at: Optional[datetime] = Field(default=None)


# ==========================================================
# TABLE 2: CATEGORIES
# ==========================================================

class Category(SQLModel, table=True):

    __tablename__ = "categories"

    category_id: Optional[int] = Field(
        default=None,
        primary_key=True
    )

    category_name: str = Field(
        unique=True,
        index=True
    )

    description: Optional[str] = Field(
        default=None
    )


# ==========================================================
# TABLE 3: BOOKS
# ==========================================================

class Book(SQLModel, table=True):

    __tablename__ = "books"

    book_id: Optional[int] = Field(
        default=None,
        primary_key=True
    )

    category_id: int = Field(
        foreign_key="categories.category_id",
        index=True
    )

    title: str

    author: str

    isbn: Optional[str] = Field(
        default=None
    )

    description: Optional[str] = Field(
        default=None
    )

    quantity: int = Field(
        default=1
    )

    available_quantity: int = Field(
        default=1
    )

    created_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )


# ==========================================================
# TABLE 4: BORROWINGS
# ==========================================================

class Borrowing(SQLModel, table=True):

    __tablename__ = "borrowings"

    borrowing_id: Optional[int] = Field(
        default=None,
        primary_key=True
    )

    user_id: int = Field(
        foreign_key="users.user_id",
        index=True
    )

    book_id: int = Field(
        foreign_key="books.book_id",
        index=True
    )

    borrowing_date: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )

    due_date: datetime

    returned_date: Optional[datetime] = Field(
        default=None
    )

    status: str = Field(
        default="Borrowed"
    )


class Message(SQLModel, table=True):
    __tablename__ = "messages"

    message_id: Optional[int] = Field(default=None, primary_key=True)
    sender_user_id: int = Field(foreign_key="users.user_id", index=True)
    recipient_user_id: int = Field(foreign_key="users.user_id", index=True)
    subject: str
    body: str
    sent_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc),
        index=True,
    )
    read_at: Optional[datetime] = Field(default=None)


class Notification(SQLModel, table=True):
    __tablename__ = "notifications"

    notification_id: Optional[int] = Field(default=None, primary_key=True)
    recipient_user_id: int = Field(foreign_key="users.user_id", index=True)
    event_type: str
    title: str
    body: str
    created_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc),
        index=True,
    )
    read_at: Optional[datetime] = Field(default=None)
    event_key: Optional[str] = Field(default=None, unique=True, index=True)


class NotificationPreference(SQLModel, table=True):
    __tablename__ = "notification_preferences"

    user_id: int = Field(primary_key=True, foreign_key="users.user_id")
    due_reminders_enabled: bool = Field(default=True)
    activity_updates_enabled: bool = Field(default=True)
    updated_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )


class FileAsset(SQLModel, table=True):
    __tablename__ = "file_assets"
    __table_args__ = (
        UniqueConstraint("owner_user_id", "purpose"),
        UniqueConstraint("book_id", "purpose"),
    )

    file_id: str = Field(primary_key=True)
    owner_user_id: Optional[int] = Field(
        default=None,
        foreign_key="users.user_id",
        index=True,
    )
    book_id: Optional[int] = Field(
        default=None,
        foreign_key="books.book_id",
        index=True,
    )
    purpose: str
    storage_key: str = Field(unique=True)
    original_filename: str
    media_type: str
    size_bytes: int
    sha256: str
    created_at: datetime = Field(
        default_factory=lambda: datetime.now(timezone.utc)
    )

