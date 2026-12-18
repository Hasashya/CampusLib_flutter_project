

from datetime import datetime, timedelta

from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import OAuth2PasswordRequestForm

from sqlmodel import Session, select

# Database connection
from database import get_session, create_db_and_tables

# Load models before creating tables
import models

from models import User, Category, Book, Borrowing

# Request and response schemas
from schemas import (
    UserRegister,
    UserLogin,
    UserRead,
    TokenResponse,
    CategoryCreate,
    CategoryUpdate,
    CategoryRead,
    BookCreate,
    BookUpdate,
    BookRead,
    BorrowingRead,
)

# Authentication functions
from auth import (
    hash_password,
    verify_password,
    create_access_token,
    get_current_user,
    librarian_only,
)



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


app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ============================================================
# STARTUP
# CREATE DATABASE TABLES
# ============================================================

@app.on_event("startup")
def startup():
    create_db_and_tables()


# ============================================================
# GENERAL ENDPOINTS
# ============================================================
=======

from datetime import datetime
from typing import Optional

from fastapi import FastAPI, HTTPException, status
from sqlmodel import SQLModel, Field, Session, create_engine, select



sqlite_url = "sqlite:///library.db"

engine = create_engine(
    sqlite_url,
    connect_args={"check_same_thread": False}
)



class BookBase(SQLModel):
    title: str
    author: str
    isbn: Optional[str] = None
    category: Optional[str] = None
    publisher: Optional[str] = None
    quantity: int = 0


class Book(BookBase, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    created_at: datetime = Field(default_factory=datetime.utcnow)



class BookCreate(BookBase):
    pass



class BookUpdate(SQLModel):
    title: Optional[str] = None
    author: Optional[str] = None
    isbn: Optional[str] = None
    category: Optional[str] = None
    publisher: Optional[str] = None
    quantity: Optional[int] = None


def create_db_and_tables():
    SQLModel.metadata.create_all(engine)



app = FastAPI(
    title="School Library Management App API",
    description="API for managing school library books",
    version="1.0.0"
)


@app.on_event("startup")
def on_startup():
    create_db_and_tables()



def get_session():
    with Session(engine) as session:
        yield session


@app.get("/")
def home():
    return {
 HEAD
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

    # Validate user role
    if user_data.role not in ["student", "librarian"]:
        raise HTTPException(
            status_code=400,
            detail="Role must be student or librarian"
        )

    # Create new user
    new_user = User(
        full_name=user_data.full_name,
        email=email,
        password_hash=hash_password(user_data.password),
        role=user_data.role
    )

    session.add(new_user)
    session.commit()
    session.refresh(new_user)

    return new_user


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

    # Check password
    if not verify_password(
        login_data.password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

    # Create access token
    access_token = create_access_token(
        user_id=user.user_id,
        role=user.role
    )

    return TokenResponse(
        access_token=access_token,
        token_type="bearer",
        user=user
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

    if not verify_password(
        form_data.password,
        user.password_hash
    ):
        raise HTTPException(
            status_code=401,
            detail="Invalid email or password"
        )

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
    current_user: User = Depends(get_current_user)
):
    return current_user


# ============================================================
# USERS ENDPOINTS
# LIBRARIAN ONLY
# ============================================================

@app.get("/users", response_model=list[UserRead])
def get_all_users(
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    users = session.exec(
        select(User).order_by(User.user_id)
    ).all()

    return users


@app.get("/users/{user_id}", response_model=UserRead)
def get_user_by_id(
    user_id: int,
    session: Session = Depends(get_session),
    librarian: User = Depends(librarian_only)
):

    user = session.get(User, user_id)

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="User not found"
        )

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
    session: Session = Depends(get_session)
):

    categories = session.exec(
        select(Category).order_by(Category.category_name)
    ).all()

    return categories



@app.get("/categories/{category_id}", response_model=CategoryRead)
def get_category(
    category_id: int,
    session: Session = Depends(get_session)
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
        quantity=book_data.quantity,
        available_quantity=book_data.quantity
    )

    session.add(new_book)
    session.commit()
    session.refresh(new_book)

    return new_book



@app.get("/books", response_model=list[BookRead])
def get_all_books(
    q: str | None = None,
    category_id: int | None = None,
    session: Session = Depends(get_session)
):

    statement = select(Book)

    # Search title, author or ISBN
    if q and q.strip():

        search_text = f"%{q.strip()}%"

        statement = statement.where(
            (Book.title.ilike(search_text))
            | (Book.author.ilike(search_text))
            | (Book.isbn.ilike(search_text))
        )

    # Filter by category
    if category_id is not None:
        statement = statement.where(
            Book.category_id == category_id
        )

    statement = statement.order_by(Book.title)

    books = session.exec(statement).all()

    return books


@app.get("/books/{book_id}", response_model=BookRead)
def get_book(
    book_id: int,
    session: Session = Depends(get_session)
):

    book = session.get(Book, book_id)

    if book is None:
        raise HTTPException(
            status_code=404,
            detail="Book not found"
        )

    return book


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

    return book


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

    session.delete(book)
    session.commit()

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
    current_user: User = Depends(get_current_user)
):

    book = session.get(Book, book_id)

    if book is None:
        raise HTTPException(
            status_code=404,
            detail="Book not found"
        )

    if book.available_quantity <= 0:
        raise HTTPException(
            status_code=400,
            detail="This book is currently unavailable"
        )

    # Prevent borrowing the same book again before returning it
    active_borrowing = session.exec(
        select(Borrowing).where(
            Borrowing.user_id == current_user.user_id,
            Borrowing.book_id == book_id,
            Borrowing.returned_date == None
        )
    ).first()

    if active_borrowing:
        raise HTTPException(
            status_code=400,
            detail="You already have an active borrowing record for this book"
        )

    borrowing_date = datetime.utcnow()
    due_date = borrowing_date + timedelta(days=14)

    new_borrowing = Borrowing(
        user_id=current_user.user_id,
        book_id=book_id,
        borrowing_date=borrowing_date,
        due_date=due_date,
        status="Borrowed"
    )

    # Reduce available copies
    book.available_quantity -= 1

    session.add(new_borrowing)
    session.add(book)

    session.commit()
    session.refresh(new_borrowing)

    return new_borrowing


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

    return borrow
=======
        "message": "Welcome to the School Library Management API"
    }



@app.get("/books", response_model=list[Book])
def get_books():
    with Session(engine) as session:
        statement = select(Book).order_by(Book.created_at.desc())
        books = session.exec(statement).all()
        return books



@app.post(
    "/books",
    response_model=Book,
    status_code=status.HTTP_201_CREATED
)
def create_book(book: BookCreate):
    with Session(engine) as session:
        new_book = Book.model_validate(book)

        session.add(new_book)
        session.commit()
        session.refresh(new_book)

        return new_book



@app.get("/books/{book_id}", response_model=Book)
def get_book(book_id: int):
    with Session(engine) as session:
        book = session.get(Book, book_id)

        if not book:
            raise HTTPException(
                status_code=404,
                detail="Book not found"
            )

        return book



@app.put("/books/{book_id}", response_model=Book)
def update_book(book_id: int, book_data: BookUpdate):
    with Session(engine) as session:
        book = session.get(Book, book_id)

        if not book:
            raise HTTPException(
                status_code=404,
                detail="Book not found"
            )

        update_data = book_data.model_dump(exclude_unset=True)
        book.sqlmodel_update(update_data)

        session.add(book)
        session.commit()
        session.refresh(book)

        return book



@app.delete("/books/{book_id}", status_code=204)
def delete_book(book_id: int):
    with Session(engine) as session:
        book = session.get(Book, book_id)

        if not book:
            raise HTTPException(
                status_code=404,
                detail="Book not found"
            )

        session.delete(book)
        session.commit()

        return None

