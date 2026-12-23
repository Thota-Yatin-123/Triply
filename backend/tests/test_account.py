import httpx
import pytest
from fastapi.testclient import TestClient

from app.account import settings
from app.core.auth import get_current_user
from app.main import app

client = TestClient(app)


@pytest.fixture(autouse=True)
def authenticated_user():
    previous = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = lambda: {
        "id": "test-user-id",
        "email": "test@example.com",
        "user_metadata": {},
    }
    yield
    app.dependency_overrides.clear()
    app.dependency_overrides.update(previous)


def test_delete_account_success(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", "test-secret")
    calls = []

    def fake_request(method, url, **kwargs):
        calls.append((method, url, kwargs))
        request = httpx.Request(method, url)
        return httpx.Response(200, request=request, json=[])

    monkeypatch.setattr("app.account.httpx.request", fake_request)

    response = client.delete("/account/me")

    assert response.status_code == 200
    assert response.json() == {"status": "deleted"}
    assert any(
        method == "DELETE" and url.endswith("/rest/v1/trips")
        for method, url, _ in calls
    )
    assert any(
        method == "DELETE" and "/auth/v1/admin/users/" in url
        for method, url, _ in calls
    )


def test_delete_account_without_service_key(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", None)
    response = client.delete("/account/me")
    assert response.status_code == 503


def test_delete_account_upstream_failure(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", "test-secret")

    def fake_request(method, url, **kwargs):
        request = httpx.Request(method, url)
        return httpx.Response(403, request=request)

    monkeypatch.setattr("app.account.httpx.request", fake_request)

    response = client.delete("/account/me")
    assert response.status_code == 502


def test_delete_account_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", "test-secret")

    def fake_request(method, url, **kwargs):
        raise httpx.ConnectError("Connection failed")

    monkeypatch.setattr("app.account.httpx.request", fake_request)

    response = client.delete("/account/me")
    assert response.status_code == 503
