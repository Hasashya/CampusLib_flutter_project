import logging
import os
import smtplib
from email.message import EmailMessage


logger = logging.getLogger(__name__)


class EmailDeliveryError(RuntimeError):
    pass


def send_email(recipient: str, subject: str, body: str) -> None:
    username = os.getenv("LIBRARY_SMTP_USERNAME", "").strip()
    password = os.getenv("LIBRARY_SMTP_APP_PASSWORD", "").replace(" ", "")
    sender = os.getenv("LIBRARY_EMAIL_FROM", username).strip()
    host = os.getenv("LIBRARY_SMTP_HOST", "smtp.gmail.com").strip()
    port_value = os.getenv("LIBRARY_SMTP_PORT", "587").strip()

    if not username or not password or not sender:
        raise EmailDeliveryError(
            "Email delivery is not configured. Set the Gmail SMTP environment variables."
        )
    try:
        port = int(port_value)
    except ValueError as error:
        raise EmailDeliveryError("LIBRARY_SMTP_PORT must be a valid port number.") from error

    message = EmailMessage()
    message["From"] = sender
    message["To"] = recipient
    message["Subject"] = subject
    message.set_content(body)

    try:
        with smtplib.SMTP(host, port, timeout=15) as smtp:
            smtp.ehlo()
            smtp.starttls()
            smtp.ehlo()
            smtp.login(username, password)
            smtp.send_message(message)
    except (OSError, smtplib.SMTPException) as error:
        logger.exception("Gmail SMTP could not deliver an email.")
        raise EmailDeliveryError(
            "Gmail SMTP could not send the email. Check the configured account and App Password."
        ) from error
