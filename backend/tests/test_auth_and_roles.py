from sqlmodel import Session, select

from conftest import login
import main
from auth import hash_password
from migrations import apply_migrations
from models import LibrarianRequest, PasswordRecoveryRequest, User


def _disable_notification_email(monkeypatch):
    import communications

    monkeypatch.setattr(communications, "send_email", lambda *args: None)


def test_student_registration_accepts_normal_email_and_logs_in_immediately(
    api_client,
):
    response = api_client.post(
        "/auth/register",
        json={
            "full_name": "New Student",
            "email": "new.student@example.com",
            "password": "Student123",
        },
    )
    assert response.status_code == 201
    assert response.json()["role"] == "student"
    assert response.json()["is_owner"] is False
    assert "password_hash" not in response.json()
    assert api_client.post(
        "/auth/login",
        json={
            "email": "new.student@example.com",
            "password": "Student123",
        },
    ).status_code == 200

    weak_password = api_client.post(
        "/auth/register",
        json={
            "full_name": "Weak Password",
            "email": "weak@example.com",
            "password": "password",
        },
    )
    assert weak_password.status_code == 422

    injected_admin = api_client.post(
        "/auth/register",
        json={
            "full_name": "Injected Admin",
            "email": "injected@example.com",
            "password": "Password123",
            "account_type": "admin",
        },
    )
    assert injected_admin.status_code == 422

    assert api_client.post("/auth/verify-email", json={}).status_code == 404
    assert api_client.post("/auth/resend-verification", json={}).status_code == 404


def test_migration_removes_only_legacy_verification_codes(api_state):
    with Session(api_state["engine"]) as session:
        original_users = [
            (
                user.user_id,
                user.email,
                user.password_hash,
                user.role,
                user.is_owner,
            )
            for user in session.exec(select(User)).all()
        ]
    with api_state["engine"].begin() as connection:
        connection.exec_driver_sql(
            "CREATE TABLE email_verification_codes "
            "(user_id INTEGER PRIMARY KEY, code_hash TEXT NOT NULL)"
        )
        connection.exec_driver_sql(
            "INSERT INTO email_verification_codes (user_id, code_hash) "
            "VALUES (1, 'legacy-test-hash')"
        )

    apply_migrations(api_state["engine"])

    with api_state["engine"].connect() as connection:
        tables = {
            row[0]
            for row in connection.exec_driver_sql(
                "SELECT name FROM sqlite_master WHERE type='table'"
            )
        }
    assert "email_verification_codes" not in tables
    with Session(api_state["engine"]) as session:
        current_users = [
            (
                user.user_id,
                user.email,
                user.password_hash,
                user.role,
                user.is_owner,
            )
            for user in session.exec(select(User)).all()
        ]
    assert current_users == original_users


def test_cors_allows_flutter_web_localhost_ports(api_client):
    allowed = api_client.options(
        "/health",
        headers={
            "Origin": "http://localhost:59321",
            "Access-Control-Request-Method": "GET",
        },
    )
    assert allowed.status_code == 200
    assert allowed.headers["access-control-allow-origin"] == "http://localhost:59321"

    rejected = api_client.options(
        "/health",
        headers={
            "Origin": "https://example.com",
            "Access-Control-Request-Method": "GET",
        },
    )
    assert rejected.status_code == 400


def test_librarian_registration_waits_for_existing_admin_approval(
    api_client, api_state, monkeypatch
):
    _disable_notification_email(monkeypatch)
    email = "new.librarian@example.com"
    password = "Librarian123"
    registration = api_client.post(
        "/auth/register",
        json={
            "full_name": "New Librarian",
            "email": email,
            "password": password,
            "account_type": "librarian",
        },
    )
    assert registration.status_code == 201
    assert registration.json()["role"] == "librarian_pending"
    assert registration.json()["is_owner"] is False

    blocked_login = api_client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert blocked_login.status_code == 403
    assert "awaiting" in blocked_login.json()["detail"].lower()

    with Session(api_state["engine"]) as session:
        librarian = session.get(User, registration.json()["user_id"])
        request = session.exec(
            select(LibrarianRequest).where(
                LibrarianRequest.user_id == librarian.user_id
            )
        ).first()
        assert request is not None
        request_id = request.request_id

    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    approved = api_client.post(
        f"/admin/librarian-requests/{request_id}/approve",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={},
    )
    assert approved.status_code == 200
    assert approved.json()["status"] == "approved"

    accepted_login = api_client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert accepted_login.status_code == 200
    assert accepted_login.json()["user"]["role"] == "librarian"


def test_rejected_librarian_registration_remains_blocked(
    api_client, monkeypatch
):
    _disable_notification_email(monkeypatch)
    email = "rejected.new.librarian@example.com"
    password = "Librarian123"
    registration = api_client.post(
        "/auth/register",
        json={
            "full_name": "Rejected Librarian",
            "email": email,
            "password": password,
            "account_type": "librarian",
        },
    )
    assert registration.status_code == 201
    token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    request_id = next(
        item["request_id"]
        for item in api_client.get(
            "/admin/librarian-requests?status_filter=pending",
            headers={"Authorization": f"Bearer {token}"},
        ).json()
        if item["applicant_email"] == email
    )
    rejected = api_client.post(
        f"/admin/librarian-requests/{request_id}/reject",
        headers={"Authorization": f"Bearer {token}"},
        json={},
    )
    assert rejected.status_code == 200
    blocked = api_client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert blocked.status_code == 403
    assert "not approved" in blocked.json()["detail"].lower()


def test_password_recovery_requires_admin_approval_and_one_time_token(
    api_client, api_state, monkeypatch
):
    _disable_notification_email(monkeypatch)
    email = "student@example.com"
    response = api_client.post(
        "/auth/password-recovery-requests",
        json={"email": email},
    )
    assert response.status_code == 202
    assert "if the account exists" in response.json()["message"].lower()

    duplicate = api_client.post(
        "/auth/password-recovery-requests",
        json={"email": email},
    )
    assert duplicate.json() == response.json()

    unknown = api_client.post(
        "/auth/password-recovery-requests",
        json={"email": "unknown@example.com"},
    )
    assert unknown.json() == response.json()
    with Session(api_state["engine"]) as session:
        requests = session.exec(
            select(PasswordRecoveryRequest).where(
                PasswordRecoveryRequest.user_id == api_state["user_ids"]["student"]
            )
        ).all()
        assert len(requests) == 1
        request_id = requests[0].request_id

    student_token = login(api_client, email, "StudentTestPassword_123")
    denied = api_client.post(
        f"/admin/password-recovery-requests/{request_id}/approve",
        headers={"Authorization": f"Bearer {student_token}"},
        json={},
    )
    assert denied.status_code == 403

    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    listed = api_client.get(
        "/admin/password-recovery-requests?status_filter=pending",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert listed.status_code == 200
    assert listed.json()[0]["email"] == email
    assert "password_hash" not in listed.json()[0]
    assert "reset_token_hash" not in listed.json()[0]

    approved = api_client.post(
        f"/admin/password-recovery-requests/{request_id}/approve",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={},
    )
    assert approved.status_code == 200
    token = approved.json()["reset_token"]
    assert isinstance(token, str) and len(token) >= 32
    with Session(api_state["engine"]) as session:
        request = session.get(PasswordRecoveryRequest, request_id)
        assert request.reset_token_hash == main._password_recovery_token_hash(token)
        assert request.reset_token_hash != token

    bad_token = api_client.post(
        "/auth/reset-password",
        json={
            "email": email,
            "reset_token": "x" * 43,
            "new_password": "NewPassword123",
        },
    )
    assert bad_token.status_code == 400

    reset = api_client.post(
        "/auth/reset-password",
        json={
            "email": email,
            "reset_token": token,
            "new_password": "NewPassword123",
        },
    )
    assert reset.status_code == 200
    assert api_client.post(
        "/auth/login",
        json={"email": email, "password": "NewPassword123"},
    ).status_code == 200
    assert api_client.post(
        "/auth/login",
        json={"email": email, "password": "StudentTestPassword_123"},
    ).status_code == 401
    with Session(api_state["engine"]) as session:
        completed = session.get(PasswordRecoveryRequest, request_id)
        assert completed.status == "completed"
        assert completed.reset_token_hash is None

    replay = api_client.post(
        "/auth/reset-password",
        json={
            "email": email,
            "reset_token": token,
            "new_password": "AnotherPassword123",
        },
    )
    assert replay.status_code == 400


def test_password_recovery_can_be_rejected_by_admin(api_client, monkeypatch):
    _disable_notification_email(monkeypatch)
    email = "student@example.com"
    api_client.post(
        "/auth/password-recovery-requests",
        json={"email": email},
    )
    admin_token = login(api_client, "admin@example.com", "AdminTestPassword_123")
    pending = api_client.get(
        "/admin/password-recovery-requests?status_filter=pending",
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    request_id = pending.json()[0]["request_id"]
    rejected = api_client.post(
        f"/admin/password-recovery-requests/{request_id}/reject",
        headers={"Authorization": f"Bearer {admin_token}"},
        json={"review_note": "Please verify your identity in person."},
    )
    assert rejected.status_code == 200
    assert rejected.json()["status"] == "rejected"

    reset = api_client.post(
        "/auth/reset-password",
        json={
            "email": email,
            "reset_token": "x" * 43,
            "new_password": "NewPassword123",
        },
    )
    assert reset.status_code == 400
    assert api_client.post(
        "/auth/login",
        json={"email": email, "password": "StudentTestPassword_123"},
    ).status_code == 200


def test_existing_owner_login_does_not_change_owner_record(api_client, api_state):
    with Session(api_state["engine"]) as session:
        owner_before = session.get(User, api_state["user_ids"]["owner"])
        original = (
            owner_before.email,
            owner_before.password_hash,
            owner_before.role,
            owner_before.is_active,
            owner_before.is_owner,
        )
    response = api_client.post(
        "/auth/login",
        json={
            "email": "owner@example.com",
            "password": "OwnerTestPassword_123",
        },
    )
    assert response.status_code == 200
    assert response.json()["user"]["is_owner"] is True
    with Session(api_state["engine"]) as session:
        owner_after = session.get(User, api_state["user_ids"]["owner"])
        assert (
            owner_after.email,
            owner_after.password_hash,
            owner_after.role,
            owner_after.is_active,
            owner_after.is_owner,
        ) == original


def test_only_owner_can_promote_an_account_to_admin(api_client, api_state):
    student_id = api_state["user_ids"]["student"]
    admin_token = login(api_client, "admin@example.com", "AdminTestPassword_123")
    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")

    denied = api_client.patch(
        f"/admin/users/{student_id}/role",
        headers={"Authorization": f"Bearer {admin_token}"},
        json={"role": "admin"},
    )
    assert denied.status_code == 403

    promoted = api_client.patch(
        f"/admin/users/{student_id}/role",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={"role": "admin"},
    )
    assert promoted.status_code == 200
    assert promoted.json()["role"] == "admin"


def test_account_roles_and_active_status_are_checked_server_side(
    api_client, api_state
):
    student_id = api_state["user_ids"]["student"]
    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )

    denied = api_client.get(
        "/users",
        headers={"Authorization": f"Bearer {student_token}"},
    )
    assert denied.status_code == 403

    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    deactivated = api_client.patch(
        f"/admin/users/{student_id}/deactivate",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert deactivated.status_code == 200
    rejected_login = api_client.post(
        "/auth/login",
        json={
            "email": "student@example.com",
            "password": "StudentTestPassword_123",
        },
    )
    assert rejected_login.status_code == 401

    owner_deactivation = api_client.patch(
        f"/admin/users/{api_state['user_ids']['owner']}/deactivate",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert owner_deactivation.status_code == 400


def test_student_account_cannot_submit_librarian_access_request(api_client):
    student_token = login(
        api_client,
        "student@example.com",
        "StudentTestPassword_123",
    )

    request = api_client.post(
        "/librarian/request",
        headers={"Authorization": f"Bearer {student_token}"},
        json={"note": "I can help with cataloguing."},
    )
    assert request.status_code == 400
    assert "Librarian account type" in request.json()["detail"]


def _create_pending_librarian(api_state, email, password):
    with Session(api_state["engine"]) as session:
        user = User(
            full_name="Existing Pending Librarian",
            email=email,
            password_hash=hash_password(password),
            role="librarian_pending",
            is_active=True,
            is_owner=False,
        )
        session.add(user)
        session.flush()
        request = LibrarianRequest(user_id=user.user_id, status="pending")
        session.add(request)
        session.commit()
        session.refresh(request)
        return request.request_id


def test_existing_librarian_request_approval_still_works(api_client, api_state):
    email = "existing.librarian@gmail.com"
    password = "ExistingLibrarianPassword_123"
    request_id = _create_pending_librarian(api_state, email, password)
    pending_login = api_client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert pending_login.status_code == 403
    assert "awaiting Owner/Admin approval" in pending_login.json()["detail"]

    pending_oauth_login = api_client.post(
        "/auth/token",
        data={"username": email, "password": password},
    )
    assert pending_oauth_login.status_code == 403

    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    listed = api_client.get(
        "/admin/librarian-requests?status_filter=pending",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert listed.status_code == 200
    assert any(item["request_id"] == request_id for item in listed.json())

    approved = api_client.post(
        f"/admin/librarian-requests/{request_id}/approve",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={},
    )
    assert approved.status_code == 200

    repeated_approval = api_client.post(
        f"/admin/librarian-requests/{request_id}/approve",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={},
    )
    assert repeated_approval.status_code == 200
    assert repeated_approval.json()["status"] == "approved"

    approved_login = api_client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert approved_login.status_code == 200
    assert approved_login.json()["user"]["role"] == "librarian"


def test_rejected_existing_librarian_request_stays_blocked(api_client, api_state):
    email = "rejected.librarian@gmail.com"
    password = "RejectedLibrarianPassword_123"
    request_id = _create_pending_librarian(api_state, email, password)
    owner_token = login(api_client, "owner@example.com", "OwnerTestPassword_123")
    listed = api_client.get(
        "/admin/librarian-requests?status_filter=pending",
        headers={"Authorization": f"Bearer {owner_token}"},
    )
    assert any(item["request_id"] == request_id for item in listed.json())
    rejected = api_client.post(
        f"/admin/librarian-requests/{request_id}/reject",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={},
    )
    assert rejected.status_code == 200

    rejected_approval = api_client.post(
        f"/admin/librarian-requests/{request_id}/approve",
        headers={"Authorization": f"Bearer {owner_token}"},
        json={},
    )
    assert rejected_approval.status_code == 400

    blocked_login = api_client.post(
        "/auth/login",
        json={"email": email, "password": password},
    )
    assert blocked_login.status_code == 403
    assert "was not approved" in blocked_login.json()["detail"]
