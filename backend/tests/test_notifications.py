import pytest
from fastapi.testclient import TestClient

from app.core.auth import get_current_user
from app.main import app

client = TestClient(app)


@pytest.fixture(autouse=True)
def authenticated_user():
    previous = app.dependency_overrides.copy()
    app.dependency_overrides[get_current_user] = lambda: {
        "id": "user-a",
        "email": "a@example.com",
        "user_metadata": {},
    }
    yield
    app.dependency_overrides.clear()
    app.dependency_overrides.update(previous)


def test_register_new_device(monkeypatch):
    calls = []

    def fake_request(method, table, **kwargs):
        calls.append(method)
        assert table == "notification_devices"

        if method == "GET":
            return FakeResponse([])

        assert method == "POST"
        assert kwargs["payload"]["user_id"] == "user-a"
        return FakeResponse([{"id": "device-1", "user_id": "user-a"}])

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.post(
        "/notifications/devices",
        json={
            "installation_id": "firebase-installation-12345",
            "platform": "android",
        },
    )

    assert response.status_code == 200
    assert response.json()["status"] == "registered"
    assert calls == ["GET", "POST"]


def test_register_device_owned_by_another_user(monkeypatch):
    def fake_request(method, table, **kwargs):
        assert method == "GET"
        return FakeResponse([{"id": "device-1", "user_id": "user-b"}])

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.post(
        "/notifications/devices",
        json={
            "installation_id": "firebase-installation-12345",
            "platform": "android",
        },
    )

    assert response.status_code == 409


def test_register_existing_device_for_same_user(monkeypatch):
    calls = []

    def fake_request(method, table, **kwargs):
        calls.append(method)
        if method == "GET":
            return FakeResponse([{"id": "device-1", "user_id": "user-a"}])
        return FakeResponse([{"id": "device-1", "user_id": "user-a"}])

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.post(
        "/notifications/devices",
        json={
            "installation_id": "firebase-installation-12345",
            "platform": "android",
        },
    )

    assert response.status_code == 200
    assert calls == ["GET", "PATCH"]


def test_unregister_device_is_scoped_to_user(monkeypatch):
    calls = []

    def fake_request(method, table, **kwargs):
        calls.append(kwargs["params"])
        return FakeResponse([])

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.delete("/notifications/devices/firebase-installation-12345")

    assert response.status_code == 200
    assert calls[0]["user_id"] == "eq.user-a"


def test_unread_count(monkeypatch):
    def fake_request(method, table, **kwargs):
        return FakeResponse([], headers={"content-range": "0-0/7"})

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.get("/notifications/unread-count")

    assert response.status_code == 200
    assert response.json() == {"unread_count": 7}


def test_list_notifications(monkeypatch):
    items = [{"id": "notification-1", "title": "Trip reminder"}]

    def fake_request(method, table, **kwargs):
        assert kwargs["params"]["user_id"] == "eq.user-a"
        return FakeResponse(items)

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.get("/notifications?limit=10&offset=5")

    assert response.status_code == 200
    assert response.json()["items"] == items
    assert response.json()["limit"] == 10
    assert response.json()["offset"] == 5


def test_mark_notification_read(monkeypatch):
    notification_id = "fbabeac2-401c-4677-bd23-7a659faac7b2"

    def fake_request(method, table, **kwargs):
        assert method == "PATCH"
        assert kwargs["params"]["id"] == f"eq.{notification_id}"
        assert kwargs["params"]["user_id"] == "eq.user-a"
        return FakeResponse([{"id": notification_id, "read_at": "now"}])

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.patch(f"/notifications/{notification_id}/read")

    assert response.status_code == 200
    assert response.json()["status"] == "read"


def test_mark_notification_read_returns_404_when_not_found(monkeypatch):
    monkeypatch.setattr(
        "app.notifications._supabase_request",
        lambda *args, **kwargs: FakeResponse([]),
    )

    response = client.patch("/notifications/fbabeac2-401c-4677-bd23-7a659faac7b2/read")

    assert response.status_code == 404


def test_mark_all_notifications_read(monkeypatch):
    calls = []

    def fake_request(method, table, **kwargs):
        calls.append(kwargs["params"])
        return FakeResponse([])

    monkeypatch.setattr("app.notifications._supabase_request", fake_request)

    response = client.patch("/notifications/read-all")

    assert response.status_code == 200
    assert response.json() == {"status": "all_read"}
    assert calls[0]["user_id"] == "eq.user-a"


class FakeResponse:
    def __init__(self, data, headers=None):
        self.data = data
        self.headers = headers or {}

    def json(self):
        return self.data
