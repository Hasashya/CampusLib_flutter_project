# ==========================================================
# SCHOOL LIBRARY MANAGEMENT SYSTEM
# PYDANTIC SCHEMAS
# ==========================================================

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, EmailStr


# ==========================================================
# 1. USER SCHEMAS
# ==========================================================

class UserRegister(BaseModel):
    full_name: str
    email: EmailStr
    password: str
    role: str = "student"


class UserLogin(BaseModel):
    email: EmailStr
    password: str


class UserRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user_id: int
    full_name: str
    email: EmailStr
    role: str
    created_at: datetime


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
    quantity: int = 1


class BookUpdate(BaseModel):
    category_id: Optional[int] = None
    title: Optional[str] = None
    author: Optional[str] = None
    isbn: Optional[str] = None
    quantity: Optional[int] = None


class BookRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    book_id: int
    category_id: int
    title: str
    author: str
    isbn: Optional[str] = None
    quantity: int
    available_quantity: int
    created_at: datetime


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
