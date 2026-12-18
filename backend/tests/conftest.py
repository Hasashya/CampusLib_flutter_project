import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import event
from sqlmodel import Session, SQLModel, create_engine

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

import main
from auth import hash_password
from database import get_session
from models import User
from migrations import apply_migrations


@pytest.fixture
def api_state(tmp_path):
    database_path = tmp_path / "test-library.db"
    engine = create_engine(
        f"sqlite:///{database_path}",
        connect_args={"check_same_thread": False},
    )

    @event.listens_for(engine, "connect")
    def enable_foreign_keys(connection, _record):
        cursor = connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    SQLModel.metadata.create_all(engine)
    apply_migrations(engine)

    with Session(engine) as session:
        owner = User(
            full_name="Test Owner",
            email="owner@example.com",
            password_hash=hash_password("OwnerTestPassword_123"),
            role="admin",
            is_active=True,
            is_owner=True,
        )
        admin = User(
            full_name="Test Admin",
            email="admin@example.com",
            password_hash=hash_password("AdminTestPassword_123"),
            role="admin",
            is_active=True,
            is_owner=False,
        )
        librarian = User(
            full_name="Test Librarian",
            email="librarian@example.com",
            password_hash=hash_password("LibrarianTestPassword_123"),
            role="librarian",
            is_active=True,
            is_owner=False,
        )
        student = User(
            full_name="Test Student",
            email="student@example.com",
            password_hash=hash_password("StudentTestPassword_123"),
            role="student",
            is_active=True,
            is_owner=False,
        )
        other_student = User(
            full_name="Other Student",
            email="other@example.com",
            password_hash=hash_password("OtherStudentPassword_123"),
            role="student",
            is_active=True,
            is_owner=False,
        )
        session.add_all([owner, admin, librarian, student, other_student])
        session.commit()
        for user in (owner, admin, librarian, student, other_student):
            session.refresh(user)
        user_ids = {
            "owner": owner.user_id,
            "admin": admin.user_id,
            "librarian": librarian.user_id,
            "student": student.user_id,
            "other_student": other_student.user_id,
        }

    def override_session():
        with Session(engine) as session:
            yield session

    main.app.dependency_overrides[get_session] = override_session
    try:
        yield {
            "engine": engine,
            "user_ids": user_ids,
            "client": TestClient(main.app),
        }
    finally:
        main.app.dependency_overrides.clear()
        engine.dispose()


@pytest.fixture
def api_client(api_state):
    client = api_state["client"]
    yield client
    client.close()


def login(client: TestClient, email: str, password: str) -> str:
    response = client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert response.status_code == 200
    return response.json()["access_token"]
