import pytest

import email_service


def test_send_email_uses_configured_gmail_smtp(monkeypatch):
    calls = []

    class FakeSMTP:
        def __init__(self, host, port, timeout):
            calls.append(("connect", host, port, timeout))

        def __enter__(self):
            return self

        def __exit__(self, exc_type, exc_value, traceback):
            return False

        def ehlo(self):
            calls.append(("ehlo",))

        def starttls(self):
            calls.append(("starttls",))

        def login(self, username, password):
            calls.append(("login", username, password))

        def send_message(self, message):
            calls.append(("message", message["To"], message["Subject"]))

    monkeypatch.setenv("LIBRARY_SMTP_HOST", "smtp.gmail.com")
    monkeypatch.setenv("LIBRARY_SMTP_PORT", "587")
    monkeypatch.setenv("LIBRARY_SMTP_USERNAME", "library@gmail.com")
    monkeypatch.setenv("LIBRARY_SMTP_APP_PASSWORD", "abcd efgh ijkl mnop")
    monkeypatch.delenv("LIBRARY_EMAIL_FROM", raising=False)
    monkeypatch.setattr(email_service.smtplib, "SMTP", FakeSMTP)

    email_service.send_email("student@gmail.com", "Library update", "Hello.")

    assert ("connect", "smtp.gmail.com", 587, 15) in calls
    assert ("login", "library@gmail.com", "abcdefghijklmnop") in calls
    assert ("message", "student@gmail.com", "Library update") in calls
    assert ("starttls",) in calls


def test_send_email_requires_private_smtp_configuration(monkeypatch):
    monkeypatch.delenv("LIBRARY_SMTP_USERNAME", raising=False)
    monkeypatch.delenv("LIBRARY_SMTP_APP_PASSWORD", raising=False)

    with pytest.raises(email_service.EmailDeliveryError, match="not configured"):
        email_service.send_email("student@gmail.com", "Update", "Hello.")
