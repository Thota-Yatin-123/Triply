from urllib.error import HTTPError, URLError

import pytest
from fastapi.testclient import TestClient

from app.account import settings
from app.core.auth import get_current_user
from app.main import app

client = TestClient(app)


@pytest.fixture(autouse=True)
def authenticated_user():
    previous_overrides = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = lambda: {
        "id": "test-user-id",
        "email": "test@example.com",
        "user_metadata": {},
    }
    yield
    app.dependency_overrides.clear()
    app.dependency_overrides.update(previous_overrides)


def test_delete_account_success(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", "test-secret")
    calls = []

    class Response:
        def __enter__(self):
            return self

        def __exit__(self, *args):
            pass

    def fake_urlopen(request, timeout):
        calls.append(request)
        assert timeout == 15
        return Response()

    monkeypatch.setattr("app.account.urlopen", fake_urlopen)

    response = client.delete("/account/me")

    assert response.status_code == 200
    assert response.json() == {"status": "deleted"}
    assert len(calls) == 1
    assert calls[0].get_method() == "DELETE"
    assert calls[0].full_url.endswith("/auth/v1/admin/users/test-user-id")


def test_delete_account_without_service_key(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", None)

    response = client.delete("/account/me")

    assert response.status_code == 503


def test_delete_account_upstream_failure(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", "test-secret")

    def fake_urlopen(request, timeout):
        raise HTTPError(request.full_url, 403, "Forbidden", {}, None)

    monkeypatch.setattr("app.account.urlopen", fake_urlopen)

    response = client.delete("/account/me")

    assert response.status_code == 502


def test_delete_account_service_unavailable(monkeypatch):
    monkeypatch.setattr(settings, "supabase_service_role_key", "test-secret")

    def fake_urlopen(request, timeout):
        raise URLError("Connection failed")

    monkeypatch.setattr("app.account.urlopen", fake_urlopen)

    response = client.delete("/account/me")

    assert response.status_code == 503
