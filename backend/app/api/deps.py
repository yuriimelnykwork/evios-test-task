from collections.abc import Generator
from typing import Annotated

import jwt
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import OAuth2PasswordBearer
from jwt.exceptions import InvalidTokenError
from pydantic import ValidationError
from sqlmodel import Session

from app.core import security
from app.core.access_log import log_authentication_failed, log_authorization_denied
from app.core.config import settings
from app.core.db import engine
from app.models import TokenPayload, User, UserRole

reusable_oauth2 = OAuth2PasswordBearer(
    tokenUrl=f"{settings.API_V1_STR}/login/access-token"
)


def get_db() -> Generator[Session, None, None]:
    with Session(engine) as session:
        yield session


SessionDep = Annotated[Session, Depends(get_db)]
TokenDep = Annotated[str, Depends(reusable_oauth2)]


def get_current_user(session: SessionDep, token: TokenDep, request: Request) -> User:
    try:
        payload = jwt.decode(
            token, settings.SECRET_KEY, algorithms=[security.ALGORITHM]
        )
        token_data = TokenPayload(**payload)
    except (InvalidTokenError, ValidationError):
        log_authentication_failed(
            path=request.url.path,
            method=request.method,
            detail="Could not validate credentials",
        )
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Could not validate credentials",
        )
    user = session.get(User, token_data.sub)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    if not user.is_active:
        raise HTTPException(status_code=400, detail="Inactive user")
    return user


CurrentUser = Annotated[User, Depends(get_current_user)]


def require_role(allowed_roles: list[UserRole]):
    def check_role(current_user: CurrentUser, request: Request) -> User:
        if current_user.role not in allowed_roles:
            log_authorization_denied(
                user=current_user,
                path=request.url.path,
                method=request.method,
                reason="insufficient_role",
                detail="The user doesn't have enough privileges",
                required_roles=[r.value for r in allowed_roles],
            )
            raise HTTPException(
                status_code=403, detail="The user doesn't have enough privileges"
            )
        return current_user
    return check_role


AdminUser = Annotated[User, Depends(require_role([UserRole.ADMIN]))]
ManagerOrAdmin = Annotated[User, Depends(require_role([UserRole.ADMIN, UserRole.MANAGER]))]
