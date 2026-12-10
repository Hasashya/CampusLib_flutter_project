from datetime import datetime

from conftest import login


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def test_books_categories_search_and_description(api_client):
    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    category = api_client.post(
        "/categories",
        headers=_auth(owner_token),
        json={"category_name": "Science", "description": "Science books"},
    )
    assert category.status_code == 201

    book = api_client.post(
        "/books",
        headers=_auth(owner_token),
        json={
            "category_id": category.json()["category_id"],
            "title": "Physics Fundamentals",
            "author": "A. Writer",
            "isbn": "9780000000001",
            "description": "An introduction to physics.",
            "quantity": 1,
        },
    )
    assert book.status_code == 201
    assert book.json()["description"] == "An introduction to physics."
    assert book.json()["available_quantity"] == 1

    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )
    search = api_client.get(
        "/books?q=Physics",
        headers=_auth(student_token),
    )
    assert search.status_code == 200
    assert search.json()[0]["book_id"] == book.json()["book_id"]

    available = api_client.get("/books/available", headers=_auth(student_token))
    assert available.status_code == 200
    assert len(available.json()) == 1

    blocked = api_client.get("/books")
    assert blocked.status_code == 401

    category_delete = api_client.delete(
        f"/categories/{category.json()['category_id']}",
        headers=_auth(owner_token),
    )
    assert category_delete.status_code == 400


def test_student_borrowing_uses_fourteen_days_and_staff_processes_return(
    api_client,
):
    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    category = api_client.post(
        "/categories",
        headers=_auth(owner_token),
        json={"category_name": "Fiction"},
    ).json()
    book = api_client.post(
        "/books",
        headers=_auth(owner_token),
        json={
            "category_id": category["category_id"],
            "title": "The Quiet River",
            "author": "B. Author",
            "quantity": 1,
        },
    ).json()
    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )
    librarian_token = login(
        api_client,
        "librarian@example.com",
        "LibrarianTestPassword_123",
    )
    other_student_token = login(
        api_client,
        "other@example.com",
        "OtherStudentPassword_123",
    )

    borrowing = api_client.post(
        f"/borrowings/borrow/{book['book_id']}",
        headers=_auth(student_token),
    )
    assert borrowing.status_code == 201
    borrowed_at = datetime.fromisoformat(borrowing.json()["borrowing_date"])
    due_at = datetime.fromisoformat(borrowing.json()["due_date"])
    assert (due_at - borrowed_at).days == 14
    assert borrowing.json()["book_title"] == "The Quiet River"

    unavailable = api_client.post(
        f"/borrowings/borrow/{book['book_id']}",
        headers=_auth(other_student_token),
    )
    assert unavailable.status_code == 400

    own_history = api_client.get(
        "/borrowings/my",
        headers=_auth(student_token),
    )
    assert len(own_history.json()) == 1

    student_return = api_client.post(
        f"/borrowings/{borrowing.json()['borrowing_id']}/return",
        headers=_auth(student_token),
    )
    assert student_return.status_code == 403

    returned = api_client.post(
        f"/borrowings/{borrowing.json()['borrowing_id']}/return",
        headers=_auth(librarian_token),
    )
    assert returned.status_code == 200
    assert returned.json()["status"] == "Returned"
    assert returned.json()["returned_date"] is not None

    double_return = api_client.post(
        f"/borrowings/{borrowing.json()['borrowing_id']}/return",
        headers=_auth(librarian_token),
    )
    assert double_return.status_code == 400

    refreshed_book = api_client.get(
        f"/books/{book['book_id']}",
        headers=_auth(student_token),
    )
    assert refreshed_book.json()["available_quantity"] == 1


def test_students_cannot_manage_categories_or_other_borrowers(api_client):
    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )
    forbidden = api_client.post(
        "/categories",
        headers=_auth(student_token),
        json={"category_name": "Private"},
    )
    assert forbidden.status_code == 403

    all_records = api_client.get("/borrowings", headers=_auth(student_token))
    assert all_records.status_code == 403
