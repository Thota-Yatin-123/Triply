from typing import Annotated, Any
from urllib.parse import quote

import httpx
from fastapi import APIRouter, Depends, HTTPException

from app.core.auth import get_current_user
from app.core.config import settings

router = APIRouter(prefix="/account", tags=["account"])

CurrentUser = Annotated[dict[str, Any], Depends(get_current_user)]


def _request(method: str, path: str, *, params=None, payload=None):
    key = settings.supabase_service_role_key
    if not key:
        raise HTTPException(503, detail="Account deletion is not configured.")

    try:
        response = httpx.request(
            method,
            f"{settings.supabase_url.rstrip('/')}/{path.lstrip('/')}",
            params=params,
            json=payload,
            headers={
                "apikey": key,
                "Authorization": f"Bearer {key}",
                "Content-Type": "application/json",
            },
            timeout=15,
        )
        response.raise_for_status()
        return response
    except httpx.TimeoutException as error:
        raise HTTPException(503, detail="Account deletion service timed out.") from error
    except httpx.RequestError as error:
        raise HTTPException(503, detail="Account deletion service is unavailable.") from error
    except httpx.HTTPStatusError as error:
        raise HTTPException(502, detail="Account data cleanup failed. Please try again.") from error


def _storage_files(bucket: str, prefix: str) -> list[str]:
    """Recursively list files beneath a user's or group's storage prefix."""
    files: list[str] = []
    folders = [prefix]

    while folders:
        current = folders.pop()
        response = _request(
            "POST",
            f"storage/v1/object/list/{quote(bucket, safe='')}",
            payload={"prefix": current, "limit": 1000, "offset": 0},
        )
        for item in response.json():
            name = item.get("name")
            if not name:
                continue
            path = f"{current.rstrip('/')}/{name}"
            if item.get("id") is not None or item.get("metadata") is not None:
                files.append(path)
            else:
                folders.append(path)

    return files


def _remove_storage_files(bucket: str, paths: list[str]) -> None:
    if paths:
        _request(
            "DELETE",
            f"storage/v1/object/{quote(bucket, safe='')}",
            payload={"prefixes": paths},
        )


@router.delete("/me")
def delete_account(user: CurrentUser) -> dict[str, str]:
    user_id = user.get("id")
    if not user_id:
        raise HTTPException(401, detail="Invalid user.")

    if not settings.supabase_service_role_key:
        raise HTTPException(
            503,
            detail="Account deletion is not configured on the server.",
        )

    # Identify groups owned by this account before Auth deletion cascades them.
    groups = _request(
        "GET",
        "rest/v1/groups",
        params={"select": "id", "owner_id": f"eq.{user_id}"},
    ).json()
    group_ids = [str(group["id"]) for group in groups if group.get("id")]

    # Collect files first. Do not remove photos belonging to groups the user
    # merely belongs to; only groups they own are included.
    profile_files = _storage_files("profile-photos", user_id)
    ticket_files = _storage_files("trip-tickets", user_id)

    group_photo_files: list[str] = []
    for group_id in group_ids:
        group_photo_files.extend(_storage_files("group-photos", group_id))

    # Storage cleanup must succeed before deleting database/Auth records.
    _remove_storage_files("profile-photos", profile_files)
    _remove_storage_files("trip-tickets", ticket_files)
    _remove_storage_files("group-photos", group_photo_files)

    # trips.user_id has no FK to auth.users, so remove those rows explicitly.
    _request(
        "DELETE",
        "rest/v1/trips",
        params={"user_id": f"eq.{user_id}"},
    )

    # Supabase cascades the user's auth-linked rows and owned groups.
    _request(
        "DELETE",
        f"auth/v1/admin/users/{quote(str(user_id), safe='')}",
    )

    return {"status": "deleted"}
