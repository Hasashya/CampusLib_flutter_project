from conftest import login
from communications import create_notification
from sqlmodel import Session


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def test_messages_are_scoped_and_recipients_can_mark_read(api_client):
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
    other_token = login(
        api_client,
        "other@example.com",
        "OtherStudentPassword_123",
    )

    sent = api_client.post(
        "/messages",
        headers=_auth(student_token),
        json={
            "recipient_email": "librarian@example.com",
            "subject": "Book question",
            "body": "Can you help me find this title?",
        },
    )
    assert sent.status_code == 201
    message_id = sent.json()["message_id"]

    inbox = api_client.get("/messages?folder=inbox", headers=_auth(librarian_token))
    assert len(inbox.json()) == 1
    assert inbox.json()[0]["is_read"] is False

    wrong_user_read = api_client.patch(
        f"/messages/{message_id}/read",
        headers=_auth(other_token),
    )
    assert wrong_user_read.status_code == 404

    marked_read = api_client.patch(
        f"/messages/{message_id}/read",
        headers=_auth(librarian_token),
    )
    assert marked_read.status_code == 200
    assert marked_read.json()["is_read"] is True
    assert marked_read.json()["read_at"] is not None

    sent_messages = api_client.get(
        "/messages?folder=sent",
        headers=_auth(student_token),
    )
    assert len(sent_messages.json()) == 1
    assert sent_messages.json()[0]["recipient_email"] == "librarian@example.com"

    student_to_student = api_client.post(
        "/messages",
        headers=_auth(student_token),
        json={
            "recipient_email": "other@example.com",
            "subject": "Not allowed",
            "body": "Students cannot message one another.",
        },
    )
    assert student_to_student.status_code == 403


def test_notifications_and_preferences_persist_with_recipient_scope(api_client):
    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )
    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    category = api_client.post(
        "/categories",
        headers=_auth(owner_token),
        json={"category_name": "History"},
    ).json()
    book = api_client.post(
        "/books",
        headers=_auth(owner_token),
        json={
            "category_id": category["category_id"],
            "title": "A Short History",
            "author": "C. Writer",
            "quantity": 1,
        },
    ).json()
    borrowing = api_client.post(
        f"/borrowings/borrow/{book['book_id']}",
        headers=_auth(student_token),
    )
    assert borrowing.status_code == 201

    unread = api_client.get(
        "/notifications?unread_only=true",
        headers=_auth(student_token),
    )
    assert any(item["event_type"] == "new_borrowing" for item in unread.json())
    notification_id = unread.json()[0]["notification_id"]

    other_unread = api_client.get(
        "/notifications?unread_only=true",
        headers=_auth(login(api_client, "other@example.com", "OtherStudentPassword_123")),
    )
    assert other_unread.json() == []

    marked = api_client.patch(
        f"/notifications/{notification_id}/read",
        headers=_auth(student_token),
    )
    assert marked.status_code == 200
    assert marked.json()["is_read"] is True

    saved_preferences = api_client.put(
        "/notification-preferences",
        headers=_auth(student_token),
        json={
            "due_reminders_enabled": False,
            "activity_updates_enabled": True,
        },
    )
    assert saved_preferences.status_code == 200
    assert api_client.get(
        "/notification-preferences",
        headers=_auth(student_token),
    ).json() == {
        "due_reminders_enabled": False,
        "activity_updates_enabled": True,
    }


def test_committed_notifications_send_email(monkeypatch, api_state):
    import communications

    sent = []
    monkeypatch.setattr(
        communications,
        "send_email",
        lambda recipient, subject, body: sent.append((recipient, subject, body)),
    )
    with Session(api_state["engine"]) as session:
        create_notification(
            session,
            api_state["user_ids"]["student"],
            "test_event",
            "Library update",
            "A test notification.",
            event_key="email-notification-test",
        )
        session.commit()

    assert sent == [
        ("student@example.com", "Library update", "A test notification.")
    ]


def test_file_upload_validation_and_download_authorization(
    api_client, api_state, monkeypatch, tmp_path
):
    import file_storage

    monkeypatch.setattr(file_storage, "STORAGE_DIR", tmp_path / "permanent-storage")
    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )
    other_token = login(
        api_client,
        "other@example.com",
        "OtherStudentPassword_123",
    )
    category = api_client.post(
        "/categories",
        headers=_auth(owner_token),
        json={"category_name": "Technology"},
    ).json()
    book = api_client.post(
        "/books",
        headers=_auth(owner_token),
        json={
            "category_id": category["category_id"],
            "title": "Computer Systems",
            "author": "D. Author",
            "quantity": 2,
        },
    ).json()

    profile = api_client.post(
        "/users/me/profile-photo",
        headers=_auth(student_token),
        files={"file": ("profile.png", b"\x89PNG\r\n\x1a\nprofile", "image/png")},
    )
    assert profile.status_code == 201
    profile_file_id = profile.json()["file_id"]

    own_download = api_client.get(
        f"/files/{profile_file_id}",
        headers=_auth(student_token),
    )
    assert own_download.status_code == 200
    assert own_download.content.endswith(b"profile")
    private_download = api_client.get(
        f"/files/{profile_file_id}",
        headers=_auth(other_token),
    )
    assert private_download.status_code == 404

    book_cover = api_client.post(
        f"/books/{book['book_id']}/files/cover",
        headers=_auth(owner_token),
        files={"file": ("cover.png", b"\x89PNG\r\n\x1a\ncover", "image/png")},
    )
    assert book_cover.status_code == 201
    pdf = api_client.post(
        f"/books/{book['book_id']}/files/pdf",
        headers=_auth(owner_token),
        files={"file": ("book.pdf", b"%PDF-1.7\nbook", "application/pdf")},
    )
    assert pdf.status_code == 201
    book_with_files = api_client.get(
        f"/books/{book['book_id']}",
        headers=_auth(student_token),
    ).json()
    assert book_with_files["cover_file_id"] == book_cover.json()["file_id"]
    assert book_with_files["pdf_file_id"] == pdf.json()["file_id"]

    pdf_download = api_client.get(
        f"/files/{pdf.json()['file_id']}",
        headers=_auth(student_token),
    )
    assert pdf_download.status_code == 200
    assert pdf_download.content.startswith(b"%PDF-")

    invalid_image = api_client.post(
        "/users/me/profile-photo",
        headers=_auth(student_token),
        files={"file": ("bad.png", b"not an image", "image/png")},
    )
    assert invalid_image.status_code == 415

    deleted = api_client.delete(
        "/users/me/profile-photo",
        headers=_auth(student_token),
    )
    assert deleted.status_code == 200
    assert api_client.get(
        f"/files/{profile_file_id}",
        headers=_auth(student_token),
    ).status_code == 404
