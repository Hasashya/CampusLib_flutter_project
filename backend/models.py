# ==========================================================
# SCHOOL LIBRARY MANAGEMENT SYSTEM
# DATABASE MODELS
# SQLModel + SQLite
# ==========================================================

from datetime import datetime
from typing import Optional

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

    created_at: datetime = Field(
        default_factory=datetime.utcnow
    )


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

    quantity: int = Field(
        default=1
    )

    available_quantity: int = Field(
        default=1
    )

    created_at: datetime = Field(
        default_factory=datetime.utcnow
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
        default_factory=datetime.utcnow
    )

    due_date: datetime

    returned_date: Optional[datetime] = Field(
        default=None
    )

    status: str = Field(
        default="Borrowed"
    )

