from fastapi import APIRouter
from pydantic.networks import EmailStr
from sqlmodel import func, select

from app.api.deps import AdminUser, ManagerOrAdmin, SessionDep
from app.models import Item, Message, User, UserRole
from app.utils import generate_test_email, send_email

router = APIRouter(prefix="/utils", tags=["utils"])


@router.post(
    "/test-email/",
    status_code=201,
)
def test_email(email_to: EmailStr, current_user: AdminUser) -> Message:
    """
    Test emails.
    """
    email_data = generate_test_email(email_to=email_to)
    send_email(
        email_to=email_to,
        subject=email_data.subject,
        html_content=email_data.html_content,
    )
    return Message(message="Test email sent")


@router.get("/health-check/")
async def health_check() -> bool:
    return True


@router.get("/metrics", response_model=dict)
def get_metrics(session: SessionDep, current_user: ManagerOrAdmin) -> dict:
    """Basic application metrics."""
    total_users = session.exec(select(func.count()).select_from(User)).one()
    total_items = session.exec(select(func.count()).select_from(Item)).one()
    users_by_role = {
        role.value: session.exec(
            select(func.count()).select_from(User).where(User.role == role)
        ).one()
        for role in UserRole
    }
    return {
        "total_users": total_users,
        "total_items": total_items,
        "users_by_role": users_by_role,
    }
