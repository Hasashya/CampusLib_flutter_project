# ==========================================================
# SCHOOL LIBRARY MANAGEMENT SYSTEM
# AUTHENTICATION AND SECURITY
# FastAPI + JWT + Password Hashing
# ==========================================================

from datetime import datetime, timedelta, timezone
import os

from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer

from jose import jwt, JWTError
from passlib.context import CryptContext

from sqlmodel import Session

from database import get_session
from models import User
from schemas import TokenData


# ==========================================================
# 1. SECURITY CONFIGURATION
# ==========================================================

# JWT secret key must be supplied through the environment.
SECRET_KEY = os.getenv("JWT_SECRET_KEY")

if not SECRET_KEY:
    raise RuntimeError(
        "JWT_SECRET_KEY environment variable is required"
    )
if len(SECRET_KEY) < 32:
    raise RuntimeError(
        "JWT_SECRET_KEY must contain at least 32 characters"
    )

ALGORITHM = "HS256"

try:
    ACCESS_TOKEN_EXPIRE_MINUTES = int(
        os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "60")
    )
except ValueError:
    raise RuntimeError(
        "ACCESS_TOKEN_EXPIRE_MINUTES must be an integer"
    )
if ACCESS_TOKEN_EXPIRE_MINUTES < 1:
    raise RuntimeError(
        "ACCESS_TOKEN_EXPIRE_MINUTES must be greater than zero"
    )


# ==========================================================
# 2. PASSWORD HASHING CONFIGURATION
# ==========================================================

# PBKDF2 securely hashes passwords.
# We do not store plain-text passwords in the database.

pwd_context = CryptContext(
    schemes=["pbkdf2_sha256"],
    deprecated="auto"
)


# ==========================================================
# 3. PASSWORD HASHING FUNCTION
# ==========================================================

def hash_password(password: str) -> str:

    return pwd_context.hash(password)


# ==========================================================
# 4. PASSWORD VERIFICATION FUNCTION
# ==========================================================

def verify_password(
    plain_password: str,
    hashed_password: str
) -> bool:

    return pwd_context.verify(
        plain_password,
        hashed_password
    )


# ==========================================================
# 5. JWT ACCESS TOKEN CREATION
# ==========================================================

def create_access_token(
    user_id: int,
    role: str
) -> str:

    expire = datetime.now(timezone.utc) + timedelta(
        minutes=ACCESS_TOKEN_EXPIRE_MINUTES
    )

    payload = {
        "sub": str(user_id),
        "role": role,
        "exp": expire
    }

    token = jwt.encode(
        payload,
        SECRET_KEY,
        algorithm=ALGORITHM
    )

    return token


# ==========================================================
# 6. OAUTH2 AUTHENTICATION CONFIGURATION
# ==========================================================

# FastAPI uses this to receive the access token from requests.
# The login endpoint will be connected in main.py.

oauth2_scheme = OAuth2PasswordBearer(
    tokenUrl="/auth/token"
)


# ==========================================================
# 7. VERIFY AND DECODE ACCESS TOKEN
# ==========================================================

def verify_token(token: str) -> TokenData:

    try:

        payload = jwt.decode(
            token,
            SECRET_KEY,
            algorithms=[ALGORITHM]
        )

        user_id = payload.get("sub")
        role = payload.get("role")

        if user_id is None:

            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Token is missing user information",
                headers={"WWW-Authenticate": "Bearer"}
            )

        return TokenData(
            user_id=int(user_id),
            role=role
        )

    except (JWTError, ValueError, TypeError):

        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired access token",
            headers={"WWW-Authenticate": "Bearer"}
        )


# ==========================================================
# 8. GET CURRENT AUTHENTICATED USER
# ==========================================================

def get_current_user(
    token: str = Depends(oauth2_scheme),
    session: Session = Depends(get_session)
) -> User:

    token_data = verify_token(token)

    user = session.get(
        User,
        token_data.user_id
    )

    if user is None:

        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User account not found",
            headers={"WWW-Authenticate": "Bearer"}
        )

    if not user.is_active:

        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="This account is deactivated",
            headers={"WWW-Authenticate": "Bearer"}
        )

    return user


# ==========================================================
# 9. LIBRARIAN ROLE PROTECTION
# ==========================================================

def librarian_only(
    current_user: User = Depends(get_current_user)
) -> User:

    if current_user.role not in ("librarian", "admin"):

        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied. Librarian privileges required."
        )

    return current_user


def admin_only(
    current_user: User = Depends(get_current_user)
) -> User:

    if current_user.role != "admin":

        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied. Admin privileges required."
        )

    return current_user


def owner_only(
    current_user: User = Depends(get_current_user)
) -> User:

    if current_user.role != "admin" or not current_user.is_owner:

        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied. Initial Owner privileges required."
        )

    return current_user


# ==========================================================
# 10. STUDENT ROLE PROTECTION
# ==========================================================

def student_only(
    current_user: User = Depends(get_current_user)
) -> User:

    if current_user.role != "student":

        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied. Student privileges required."
        )

    return current_user
