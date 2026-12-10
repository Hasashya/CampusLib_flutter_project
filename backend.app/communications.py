from datetime import datetime, timedelta, timezone
import logging
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import event
from sqlalchemy.orm import Session as SQLAlchemySession
from sqlmodel import Session, select, update

from auth import get_current_user
from database import get_session
from email_service import EmailDeliveryError, send_email
from models import (
    Borrowing,
    Book,
    Message,
    Notification,
    NotificationPreference,
    User,
)
from schemas import (
    MessageCreate,
    MessageRead,
    NotificationPreferences,
    NotificationRead,
)


router = APIRouter()
logger = logging.getLogger(__name__)
_PENDING_NOTIFICATION_EMAILS = "library_notification_emails"


@event.listens_for(SQLAlchemySession, "after_commit")
def _send_committed_notification_emails(session: SQLAlchemySession) -> None:
    pending = session.info.pop(_PENDING_NOTIFICATION_EMAILS, ())
    for recipient, subject, body in pending:
        try:
            send_email(recipient, subject, body)
        except EmailDeliveryError as error:
            logger.error("A library notification email could not be sent: %s", error)


def _utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def create_notification(
    session: Session,
    recipient_user_id: int,
    event_type: str,
    title: str,
    body: str,
    event_key: str | None = None,
) -> Notification | None:
    preferences = session.get(NotificationPreference, recipient_user_id)
    if preferences is not None:
        is_due_reminder = event_type in ("due_reminder", "overdue_borrowing")
        if is_due_reminder and not preferences.due_reminders_enabled:
            return None
        if not is_due_reminder and not preferences.activity_updates_enabled:
            return None

    if event_key is not None:
        existing = session.exec(
            select(Notification).where(Notification.event_key == event_key)
        ).first()
        if existing is not None:
            return existing

    notification = Notification(
        recipient_user_id=recipient_user_id,
        event_type=event_type,
        title=title,
        body=body,
        event_key=event_key,
    )
    session.add(notification)
    recipient = session.get(User, recipient_user_id)
    if recipient is not None:
        session.info.setdefault(_PENDING_NOTIFICATION_EMAILS, []).append(
            (recipient.email, title, body)
        )
    return notification


def _message_read(session: Session, message: Message) -> dict:
    sender = session.get(User, message.sender_user_id)
    recipient = session.get(User, message.recipient_user_id)
    return {
        "message_id": message.message_id,
        "sender_user_id": message.sender_user_id,
        "recipient_user_id": message.recipient_user_id,
        "sender_name": sender.full_name if sender else "",
        "sender_email": sender.email if sender else "",
        "recipient_name": recipient.full_name if recipient else "",
        "recipient_email": recipient.email if recipient else "",
        "subject": message.subject,
        "body": message.body,
        "sent_at": message.sent_at,
        "read_at": message.read_at,
        "is_read": message.read_at is not None,
    }


def _notification_read(notification: Notification) -> dict:
    return {
        "notification_id": notification.notification_id,
        "event_type": notification.event_type,
        "title": notification.title,
        "body": notification.body,
        "created_at": notification.created_at,
        "read_at": notification.read_at,
        "is_read": notification.read_at is not None,
    }


@router.post(
    "/messages",
    response_model=MessageRead,
    status_code=status.HTTP_201_CREATED,
)
def send_message(
    message_data: MessageCreate,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    recipient_email = str(message_data.recipient_email).strip().lower()
    recipient = session.exec(
        select(User).where(User.email == recipient_email)
    ).first()
    if recipient is None or not recipient.is_active:
        raise HTTPException(status_code=404, detail="Message recipient not found")

    if current_user.role == "student":
        if recipient.role not in ("librarian", "admin"):
            raise HTTPException(
                status_code=403,
                detail="Students may only message library staff.",
            )
    elif current_user.role in ("librarian", "admin"):
        if recipient.role != "student":
            raise HTTPException(
                status_code=403,
                detail="Library staff may only message students.",
            )
    else:
        raise HTTPException(status_code=403, detail="Messaging is not permitted.")

    message = Message(
        sender_user_id=current_user.user_id,
        recipient_user_id=recipient.user_id,
        subject=message_data.subject.strip(),
        body=message_data.body.strip(),
    )
    if not message.subject or not message.body:
        raise HTTPException(
            status_code=422,
            detail="Subject and message body cannot be blank.",
        )
    session.add(message)
    session.commit()
    session.refresh(message)
    return _message_read(session, message)


@router.get("/messages", response_model=list[MessageRead])
def get_messages(
    folder: Literal["inbox", "sent"] = "inbox",
    unread_only: bool = False,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    user_column = (
        Message.recipient_user_id if folder == "inbox" else Message.sender_user_id
    )
    statement = select(Message).where(user_column == current_user.user_id)
    if unread_only and folder == "inbox":
        statement = statement.where(Message.read_at.is_(None))
    messages = session.exec(
        statement.order_by(Message.sent_at.desc())
    ).all()
    return [_message_read(session, message) for message in messages]


@router.patch("/messages/{message_id}/read", response_model=MessageRead)
def mark_message_read(
    message_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    message = session.get(Message, message_id)
    if message is None or message.recipient_user_id != current_user.user_id:
        raise HTTPException(status_code=404, detail="Message not found")
    if message.read_at is None:
        message.read_at = datetime.now(timezone.utc)
        session.add(message)
        session.commit()
        session.refresh(message)
    return _message_read(session, message)


def _refresh_due_notifications(session: Session, current_user: User) -> None:
    now = datetime.now(timezone.utc)
    if current_user.role == "student":
        statement = select(Borrowing).where(
            Borrowing.user_id == current_user.user_id,
            Borrowing.returned_date.is_(None),
        )
    else:
        statement = select(Borrowing).where(Borrowing.returned_date.is_(None))

    for borrowing in session.exec(statement).all():
        due_date = _utc(borrowing.due_date)
        if due_date <= now:
            event_type = "overdue_borrowing"
            title = "Overdue book"
            body = f"Borrowing record {borrowing.borrowing_id} is overdue."
        elif due_date <= now + timedelta(days=1):
            event_type = "due_reminder"
            title = "Return due soon"
            body = f"Borrowing record {borrowing.borrowing_id} is due soon."
        else:
            continue

        book = session.get(Book, borrowing.book_id)
        if book is not None:
            body = f"{book.title}: {body}"
        create_notification(
            session,
            current_user.user_id,
            event_type,
            title,
            body,
            event_key=f"{event_type}:{borrowing.borrowing_id}:{current_user.user_id}",
        )
    session.commit()


@router.get("/notifications", response_model=list[NotificationRead])
def get_notifications(
    unread_only: bool = False,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    _refresh_due_notifications(session, current_user)
    statement = select(Notification).where(
        Notification.recipient_user_id == current_user.user_id
    )
    if unread_only:
        statement = statement.where(Notification.read_at.is_(None))
    notifications = session.exec(
        statement.order_by(Notification.created_at.desc())
    ).all()
    return [_notification_read(notification) for notification in notifications]


@router.patch("/notifications/read-all")
def mark_all_notifications_read(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    result = session.exec(
        update(Notification)
        .where(
            Notification.recipient_user_id == current_user.user_id,
            Notification.read_at.is_(None),
        )
        .values(read_at=datetime.now(timezone.utc))
    )
    session.commit()
    return {"updated_count": result.rowcount or 0}


@router.patch(
    "/notifications/{notification_id}/read",
    response_model=NotificationRead,
)
def mark_notification_read(
    notification_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    notification = session.get(Notification, notification_id)
    if (
        notification is None
        or notification.recipient_user_id != current_user.user_id
    ):
        raise HTTPException(status_code=404, detail="Notification not found")
    if notification.read_at is None:
        notification.read_at = datetime.now(timezone.utc)
        session.add(notification)
        session.commit()
        session.refresh(notification)
    return _notification_read(notification)


@router.get(
    "/notification-preferences",
    response_model=NotificationPreferences,
)
def get_notification_preferences(
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    preferences = session.get(NotificationPreference, current_user.user_id)
    if preferences is None:
        return {
            "due_reminders_enabled": True,
            "activity_updates_enabled": True,
        }
    return {
        "due_reminders_enabled": preferences.due_reminders_enabled,
        "activity_updates_enabled": preferences.activity_updates_enabled,
    }


@router.put(
    "/notification-preferences",
    response_model=NotificationPreferences,
)
def update_notification_preferences(
    preferences_data: NotificationPreferences,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    preferences = session.get(NotificationPreference, current_user.user_id)
    if preferences is None:
        preferences = NotificationPreference(user_id=current_user.user_id)
    preferences.due_reminders_enabled = preferences_data.due_reminders_enabled
    preferences.activity_updates_enabled = preferences_data.activity_updates_enabled
    preferences.updated_at = datetime.now(timezone.utc)
    session.add(preferences)
    session.commit()
    session.refresh(preferences)
    return {
        "due_reminders_enabled": preferences.due_reminders_enabled,
        "activity_updates_enabled": preferences.activity_updates_enabled,
    }
