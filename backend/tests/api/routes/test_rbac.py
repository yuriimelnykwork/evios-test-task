from fastapi.testclient import TestClient

from app.core.config import settings


class TestListUsers:
    """GET /users/ — admin and manager can list, member cannot."""

    def test_admin_can_list_users(
        self, client: TestClient, superuser_token_headers: dict[str, str]
    ) -> None:
        r = client.get(f"{settings.API_V1_STR}/users/", headers=superuser_token_headers)
        assert r.status_code == 200
        assert "count" in r.json()

    def test_manager_can_list_users(
        self, client: TestClient, manager_token_headers: dict[str, str]
    ) -> None:
        r = client.get(f"{settings.API_V1_STR}/users/", headers=manager_token_headers)
        assert r.status_code == 200
        assert "count" in r.json()

    def test_member_cannot_list_users(
        self, client: TestClient, member_token_headers: dict[str, str]
    ) -> None:
        r = client.get(f"{settings.API_V1_STR}/users/", headers=member_token_headers)
        assert r.status_code == 403


class TestCreateUser:
    """POST /users/ — only admin can create users."""

    def test_admin_can_create_user(
        self, client: TestClient, superuser_token_headers: dict[str, str]
    ) -> None:
        data = {
            "email": "rbac-test-create@example.com",
            "password": "testpassword123",
        }
        r = client.post(
            f"{settings.API_V1_STR}/users/",
            headers=superuser_token_headers,
            json=data,
        )
        assert r.status_code == 200
        assert r.json()["email"] == data["email"]

    def test_manager_cannot_create_user(
        self, client: TestClient, manager_token_headers: dict[str, str]
    ) -> None:
        data = {
            "email": "rbac-test-manager-create@example.com",
            "password": "testpassword123",
        }
        r = client.post(
            f"{settings.API_V1_STR}/users/",
            headers=manager_token_headers,
            json=data,
        )
        assert r.status_code == 403

    def test_member_cannot_create_user(
        self, client: TestClient, member_token_headers: dict[str, str]
    ) -> None:
        data = {
            "email": "rbac-test-member-create@example.com",
            "password": "testpassword123",
        }
        r = client.post(
            f"{settings.API_V1_STR}/users/",
            headers=member_token_headers,
            json=data,
        )
        assert r.status_code == 403


class TestMetrics:
    """GET /utils/metrics — admin and manager can view, member cannot."""

    def test_admin_can_view_metrics(
        self, client: TestClient, superuser_token_headers: dict[str, str]
    ) -> None:
        r = client.get(
            f"{settings.API_V1_STR}/utils/metrics", headers=superuser_token_headers
        )
        assert r.status_code == 200
        data = r.json()
        assert "total_users" in data
        assert "total_items" in data
        assert "users_by_role" in data

    def test_manager_can_view_metrics(
        self, client: TestClient, manager_token_headers: dict[str, str]
    ) -> None:
        r = client.get(
            f"{settings.API_V1_STR}/utils/metrics", headers=manager_token_headers
        )
        assert r.status_code == 200

    def test_member_cannot_view_metrics(
        self, client: TestClient, member_token_headers: dict[str, str]
    ) -> None:
        r = client.get(
            f"{settings.API_V1_STR}/utils/metrics", headers=member_token_headers
        )
        assert r.status_code == 403


class TestOwnProfile:
    """All roles can access their own profile."""

    def test_member_can_read_own_profile(
        self, client: TestClient, member_token_headers: dict[str, str]
    ) -> None:
        r = client.get(
            f"{settings.API_V1_STR}/users/me", headers=member_token_headers
        )
        assert r.status_code == 200
        assert r.json()["role"] == "member"

    def test_member_can_update_own_profile(
        self, client: TestClient, member_token_headers: dict[str, str]
    ) -> None:
        r = client.patch(
            f"{settings.API_V1_STR}/users/me",
            headers=member_token_headers,
            json={"full_name": "Updated Name"},
        )
        assert r.status_code == 200
        assert r.json()["full_name"] == "Updated Name"
