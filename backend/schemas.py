# ==========================================================
# SCHOOL LIBRARY MANAGEMENT SYSTEM
# PYDANTIC SCHEMAS
# ==========================================================

from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator


def _validate_password_strength(value: str) -> str:
    if not any(character.isalpha() for character in value) or not any(
        character.isdigit() for character in value
    ):
        raise ValueError("Password must contain at least one letter and one number.")
    return value


# ==========================================================
# 1. USER SCHEMAS
# ==========================================================

class UserRegister(BaseModel):
    model_config = ConfigDict(extra="forbid")

    full_name: str
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    account_type: Literal["student", "librarian"] = "student"

    @field_validator("password")
    @classmethod
    def password_strength(cls, value: str) -> str:
        return _validate_password_strength(value)


class UserLogin(BaseModel):
    email: EmailStr
    password: str


class PasswordChange(BaseModel):
    model_config = ConfigDict(extra="forbid")

    current_password: str
    new_password: str = Field(min_length=12, max_length=128)


class UserRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user_id: int
    full_name: str
    email: EmailStr
    role: str
    is_active: bool
    is_owner: bool
    created_at: datetime
    profile_photo_file_id: Optional[str] = None


class LibrarianRequestCreate(BaseModel):
    note: Optional[str] = None


class LibrarianRequestRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    request_id: int
    user_id: int
    status: str
    requested_at: datetime
    reviewed_at: Optional[datetime] = None
    reviewed_by_user_id: Optional[int] = None
    review_note: Optional[str] = None
    applicant_note: Optional[str] = None
    applicant_full_name: Optional[str] = None
    applicant_email: Optional[EmailStr] = None


class LibrarianRequestReview(BaseModel):
    review_note: Optional[str] = None


class PasswordRecoveryRequestCreate(BaseModel):
    email: EmailStr


class PasswordRecoveryReset(BaseModel):
    email: EmailStr
    reset_token: str = Field(min_length=32, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def password_strength(cls, value: str) -> str:
        return _validate_password_strength(value)


class PasswordRecoveryRequestReview(BaseModel):
    review_note: Optional[str] = None


class PasswordRecoveryRequestRead(BaseModel):
    request_id: int
    user_id: int
    full_name: str
    email: EmailStr
    status: str
    requested_at: datetime
    reviewed_at: Optional[datetime] = None
    reviewed_by_user_id: Optional[int] = None
    reset_token_expires_at: Optional[datetime] = None
    completed_at: Optional[datetime] = None
    review_note: Optional[str] = None


class PasswordRecoveryReviewResult(PasswordRecoveryRequestRead):
    reset_token: Optional[str] = None


class LibrarianCreate(BaseModel):
    full_name: str
    email: EmailStr
    password: str = Field(min_length=12, max_length=128)


class AccountStatusUpdate(BaseModel):
    is_active: bool


class RoleUpdate(BaseModel):
    role: str


# ==========================================================
# 2. AUTHENTICATION SCHEMAS
# ==========================================================

class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserRead


class TokenData(BaseModel):
    user_id: Optional[int] = None
    role: Optional[str] = None


# ==========================================================
# 3. CATEGORY SCHEMAS
# ==========================================================

class CategoryCreate(BaseModel):
    category_name: str
    description: Optional[str] = None


class CategoryUpdate(BaseModel):
    category_name: Optional[str] = None
    description: Optional[str] = None


class CategoryRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    category_id: int
    category_name: str
    description: Optional[str] = None


# ==========================================================
# 4. BOOK SCHEMAS
# ==========================================================

class BookCreate(BaseModel):
    category_id: int
    title: str
    author: str
    isbn: Optional[str] = None
    description: Optional[str] = None
    quantity: int = 1


class BookUpdate(BaseModel):
    category_id: Optional[int] = None
    title: Optional[str] = None
    author: Optional[str] = None
    isbn: Optional[str] = None
    description: Optional[str] = None
    quantity: Optional[int] = None


class BookRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    book_id: int
    category_id: int
    title: str
    author: str
    isbn: Optional[str] = None
    description: Optional[str] = None
    quantity: int
    available_quantity: int
    created_at: datetime
    cover_file_id: Optional[str] = None
    pdf_file_id: Optional[str] = None


# ==========================================================
# 5. BORROWING SCHEMAS
# ==========================================================

class BorrowingCreate(BaseModel):
    book_id: int


class BorrowingRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    borrowing_id: int
    user_id: int
    book_id: int
    borrowing_date: datetime
    due_date: datetime
    returned_date: Optional[datetime] = None
    status: str
    borrower_name: Optional[str] = None
    borrower_email: Optional[str] = None
    book_title: Optional[str] = None
    is_overdue: bool = False


class MessageCreate(BaseModel):
    recipient_email: EmailStr
    subject: str = Field(min_length=1, max_length=200)
    body: str = Field(min_length=1, max_length=10000)


class MessageRead(BaseModel):
    message_id: int
    sender_user_id: int
    recipient_user_id: int
    sender_name: str
    sender_email: EmailStr
    recipient_name: str
    recipient_email: EmailStr
    subject: str
    body: str
    sent_at: datetime
    read_at: Optional[datetime] = None
    is_read: bool


class NotificationRead(BaseModel):
    notification_id: int
    event_type: str
    title: str
    body: str
    created_at: datetime
    read_at: Optional[datetime] = None
    is_read: bool


class NotificationPreferences(BaseModel):
    due_reminders_enabled: bool
    activity_updates_enabled: bool


class FileAssetRead(BaseModel):
    file_id: str
    purpose: str
    original_filename: str
    media_type: str
    size_bytes: int
    created_at: datetime
