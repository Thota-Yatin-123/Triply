from datetime import UTC, datetime
from typing import Annotated, Any, Literal
from urllib.parse import quote
from uuid import UUID

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from app.core.auth import get_current_user
from app.core.config import settings

router = APIRouter(prefix="/notifications", tags=["notifications"])

CurrentUser = Annotated[dict[str, Any], Depends(get_current_user)]


class DeviceRegistration(BaseModel):
    installation_id: str = Field(min_length=10, max_length=256)
    platform: Literal["android", "ios"]
    device_name: str | None = Field(default=None, max_length=120)
    app_version: str | None = Field(default=None, max_length=40)


def _supabase_request(
    method: str,
    table: str,
    *,
    params: dict[str, str] | None = None,
    payload: dict[str, Any] | None = None,
    prefer: str | None = None,
) -> httpx.Response:
    service_key = settings.supabase_service_role_key

    if not service_key:
        raise HTTPException(
            status_code=503,
            detail="Notification storage is not configured.",
        )

    headers = {
        "apikey": service_key,
        "Authorization": f"Bearer {service_key}",
        "Content-Type": "application/json",
    }

    if prefer:
        headers["Prefer"] = prefer

    url = f"{settings.supabase_url.rstrip('/')}/rest/v1/{quote(table, safe='')}"

    try:
        response = httpx.request(
            method,
            url,
            params=params,
            json=payload,
            headers=headers,
            timeout=12,
        )
        response.raise_for_status()
        return response
    except httpx.TimeoutException as error:
        raise HTTPException(
            status_code=503,
            detail="Notification storage timed out.",
        ) from error
    except httpx.RequestError as error:
        raise HTTPException(
            status_code=503,
            detail="Notification storage is unavailable.",
        ) from error
    except httpx.HTTPStatusError as error:
        raise HTTPException(
            status_code=502,
            detail="Notification storage request failed.",
        ) from error


def _user_id(user: dict[str, Any]) -> str:
    value = user.get("id")
    if not value:
        raise HTTPException(status_code=401, detail="Invalid user.")
    return str(value)


@router.post("/devices")
def register_device(
    body: DeviceRegistration,
    user: CurrentUser,
) -> dict[str, Any]:
    user_id = _user_id(user)
    now = datetime.now(UTC).isoformat()

    existing = _supabase_request(
        "GET",
        "notification_devices",
        params={
            "select": "id,user_id",
            "installation_id": f"eq.{body.installation_id}",
            "limit": "1",
        },
    ).json()

    if existing and existing[0]["user_id"] != user_id:
        raise HTTPException(
            status_code=409,
            detail="This device is registered to another account.",
        )

    payload = {
        "user_id": user_id,
        "installation_id": body.installation_id,
        "platform": body.platform,
        "device_name": body.device_name,
        "app_version": body.app_version,
        "updated_at": now,
        "last_seen_at": now,
    }

    if existing:
        response = _supabase_request(
            "PATCH",
            "notification_devices",
            params={
                "id": f"eq.{existing[0]['id']}",
                "user_id": f"eq.{user_id}",
            },
            payload=payload,
            prefer="return=representation",
        )
    else:
        response = _supabase_request(
            "POST",
            "notification_devices",
            payload=payload,
            prefer="return=representation",
        )

    rows = response.json()
    if not rows:
        raise HTTPException(
            status_code=502,
            detail="Device registration was not saved.",
        )

    return {"status": "registered", "device": rows[0]}


@router.delete("/devices/{installation_id}")
def unregister_device(
    installation_id: str,
    user: CurrentUser,
) -> dict[str, str]:
    _supabase_request(
        "DELETE",
        "notification_devices",
        params={
            "user_id": f"eq.{_user_id(user)}",
            "installation_id": f"eq.{installation_id}",
        },
    )
    return {"status": "unregistered"}


@router.get("/unread-count")
def unread_count(user: CurrentUser) -> dict[str, int]:
    response = _supabase_request(
        "GET",
        "notifications",
        params={
            "select": "id",
            "user_id": f"eq.{_user_id(user)}",
            "read_at": "is.null",
            "limit": "1",
        },
        prefer="count=exact",
    )

    content_range = response.headers.get("content-range", "*/0")
    total = content_range.rsplit("/", 1)[-1]

    try:
        count = int(total)
    except ValueError:
        count = 0

    return {"unread_count": count}


@router.get("")
def list_notifications(
    user: CurrentUser,
    limit: Annotated[int, Query(ge=1, le=100)] = 30,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> dict[str, Any]:
    response = _supabase_request(
        "GET",
        "notifications",
        params={
            "select": ("id,type,title,body,data,created_at,read_at"),
            "user_id": f"eq.{_user_id(user)}",
            "order": "created_at.desc",
            "limit": str(limit),
            "offset": str(offset),
        },
    )

    return {
        "items": response.json(),
        "limit": limit,
        "offset": offset,
    }


@router.patch("/{notification_id}/read")
def mark_notification_read(
    notification_id: UUID,
    user: CurrentUser,
) -> dict[str, Any]:
    response = _supabase_request(
        "PATCH",
        "notifications",
        params={
            "id": f"eq.{notification_id}",
            "user_id": f"eq.{_user_id(user)}",
            "read_at": "is.null",
        },
        payload={"read_at": datetime.now(UTC).isoformat()},
        prefer="return=representation",
    )

    rows = response.json()
    if not rows:
        raise HTTPException(
            status_code=404,
            detail="Unread notification not found.",
        )

    return {"status": "read", "notification": rows[0]}


@router.patch("/read-all")
def mark_all_notifications_read(
    user: CurrentUser,
) -> dict[str, str]:
    _supabase_request(
        "PATCH",
        "notifications",
        params={
            "user_id": f"eq.{_user_id(user)}",
            "read_at": "is.null",
        },
        payload={"read_at": datetime.now(UTC).isoformat()},
    )

    return {"status": "all_read"}


class TestPushRequest(BaseModel):
    title: str = Field(default="Triply Test", min_length=1, max_length=100)
    body: str = Field(
        default="Your Triply notifications are working!",
        min_length=1,
        max_length=500,
    )


def _send_firebase_push(
    installation_ids: list[str],
    title: str,
    body: str,
) -> dict[str, int]:
    from pathlib import Path

    import firebase_admin
    from firebase_admin import credentials, messaging

    configured_path = settings.firebase_service_account_path
    credential_path = Path(
        configured_path or "~/.config/triply/firebase-service-account.json"
    ).expanduser()

    if not credential_path.is_file():
        raise HTTPException(
            status_code=503,
            detail="Firebase service account is not configured.",
        )

    try:
        app = firebase_admin.get_app()
    except ValueError:
        try:
            credential = credentials.Certificate(str(credential_path))
            app = firebase_admin.initialize_app(credential)
        except Exception as error:
            raise HTTPException(
                status_code=503,
                detail="Firebase initialization failed.",
            ) from error

    messages = [
        messaging.Message(
            fid=installation_id,
            notification=messaging.Notification(
                title=title,
                body=body,
            ),
            data={"type": "test"},
        )
        for installation_id in installation_ids
    ]

    try:
        result = messaging.send_each(messages, app=app)
    except Exception as error:
        raise HTTPException(
            status_code=502,
            detail="Firebase push delivery failed.",
        ) from error

    return {
        "success_count": result.success_count,
        "failure_count": result.failure_count,
    }


@router.post("/test-push")
def send_test_push(
    body: TestPushRequest,
    user: CurrentUser,
) -> dict[str, Any]:
    user_id = _user_id(user)

    response = _supabase_request(
        "GET",
        "notification_devices",
        params={
            "select": "installation_id",
            "user_id": f"eq.{user_id}",
        },
    )

    devices = response.json()
    installation_ids = [
        device["installation_id"]
        for device in devices
        if device.get("installation_id")
    ]

    if not installation_ids:
        raise HTTPException(
            status_code=404,
            detail="No registered notification devices found.",
        )

    result = _send_firebase_push(
        installation_ids,
        body.title,
        body.body,
    )

    return {
        "status": "sent" if result["success_count"] else "failed",
        "devices_targeted": len(installation_ids),
        **result,
    }
