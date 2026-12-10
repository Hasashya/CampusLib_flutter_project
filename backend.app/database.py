# ==========================================================
# SCHOOL LIBRARY MANAGEMENT SYSTEM
# DATABASE CONNECTION
# SQLite + SQLModel
# ==========================================================

from pathlib import Path

from sqlalchemy import event
from sqlmodel import SQLModel, Session, create_engine

from migrations import apply_migrations


# ==========================================================
# 1. DATABASE FILE LOCATION
# ==========================================================

# Get the location of the current backend folder
BASE_DIR = Path(__file__).resolve().parent

# SQLite database file
DATABASE_FILE = BASE_DIR / "liblink.db"

# Database connection URL
DATABASE_URL = f"sqlite:///{DATABASE_FILE}"


# ==========================================================
# 2. DATABASE ENGINE
# ==========================================================

# The engine manages the connection between Python and SQLite.
# check_same_thread=False allows SQLite to work with FastAPI
# across different threads.

engine = create_engine(
    DATABASE_URL,
    connect_args={"check_same_thread": False},
    echo=False
)


@event.listens_for(engine, "connect")
def enable_sqlite_foreign_keys(connection, _record):
    cursor = connection.cursor()
    cursor.execute("PRAGMA foreign_keys=ON")
    cursor.close()


# ==========================================================
# 3. DATABASE SESSION
# ==========================================================

# This function provides a database session to API endpoints.
# Each request gets a session, and it is closed afterward.

def get_session():
    with Session(engine) as session:
        yield session


# ==========================================================
# 4. CREATE DATABASE TABLES
# ==========================================================

# This function will create our database tables.
# The actual four tables will be defined in models.py.
# main.py will call this function when the application starts.

def create_db_and_tables():
    SQLModel.metadata.create_all(engine)
    apply_migrations(engine)

