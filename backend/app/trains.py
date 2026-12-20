import re
from datetime import UTC, datetime, timedelta
from typing import Annotated, Any

import httpx
import psycopg
from fastapi import APIRouter, Depends, HTTPException
from psycopg.types.json import Jsonb

from app.core.auth import get_current_user
from app.core.config import settings

router = APIRouter(prefix="/trains", tags=["trains"])

CurrentUser = Annotated[dict[str, Any], Depends(get_current_user)]
CACHE_TTL = timedelta(hours=24)


def _validate(number: str, station: str) -> tuple[str, str]:
    number = number.strip().upper()
    station = station.strip().upper()

    if not re.fullmatch(r"[0-9A-Z _/-]{1,20}", number):
        raise HTTPException(status_code=400, detail="Invalid train number.")
    if not re.fullmatch(r"[A-Z0-9]{1,10}", station):
        raise HTTPException(status_code=400, detail="Invalid boarding station code.")

    return number, station


def _database_url() -> str:
    url = settings.database_url or ""
    return url.replace("postgresql+psycopg://", "postgresql://", 1)


def _read_cache(number: str, station: str) -> dict[str, Any] | None:
    if not settings.database_url:
        return None

    try:
        with psycopg.connect(_database_url(), connect_timeout=5) as conn:
            row = conn.execute(
                """
                SELECT payload, expires_at
                FROM railway_coach_cache
                WHERE train_number = %s
                  AND station_code = %s
                  AND expires_at > NOW()
                """,
                (number, station),
            ).fetchone()
        if row:
            return {"payload": row[0], "expires_at": row[1]}
    except psycopg.Error:
        return None

    return None


def _write_cache(
    number: str,
    station: str,
    payload: dict[str, Any],
) -> None:
    if not settings.database_url:
        return

    try:
        with psycopg.connect(_database_url(), connect_timeout=5) as conn:
            conn.execute(
                """
                INSERT INTO railway_coach_cache
                    (train_number, station_code, payload, fetched_at, expires_at)
                VALUES (%s, %s, %s, NOW(), NOW() + INTERVAL '24 hours')
                ON CONFLICT (train_number, station_code)
                DO UPDATE SET
                    payload = EXCLUDED.payload,
                    fetched_at = NOW(),
                    expires_at = NOW() + INTERVAL '24 hours'
                """,
                (number, station, Jsonb(payload)),
            )
    except psycopg.Error:
        pass


@router.get("/{number}/coaches/{station}")
def get_station_coaches(
    number: str,
    station: str,
    user: CurrentUser,
) -> dict[str, Any]:
    number, station = _validate(number, station)

    if not settings.railradar_api_key:
        raise HTTPException(
            status_code=503,
            detail="Coach positioning is not configured.",
        )

    cached = _read_cache(number, station)
    if cached:
        return {
            **cached["payload"],
            "triplyCache": {
                "hit": True,
                "expiresAt": cached["expires_at"].isoformat(),
            },
        }

    url = f"https://api.railradar.in/v1/trains/{number}/coaches/{station}"

    try:
        response = httpx.get(
            url,
            headers={
                "Authorization": f"Bearer {settings.railradar_api_key}",
                "Accept": "application/json",
            },
            timeout=15,
        )
    except httpx.TimeoutException as error:
        raise HTTPException(
            status_code=504,
            detail="Coach positioning request timed out.",
        ) from error
    except httpx.HTTPError as error:
        raise HTTPException(
            status_code=502,
            detail="Coach positioning service is unavailable.",
        ) from error

    if response.status_code == 404:
        raise HTTPException(
            status_code=404,
            detail="Coach positioning is unavailable for this train or station.",
        )
    if response.status_code == 429:
        raise HTTPException(
            status_code=503,
            detail="Coach positioning is temporarily rate-limited.",
        )
    if response.status_code >= 400:
        raise HTTPException(
            status_code=502,
            detail="Coach positioning provider returned an error.",
        )

    try:
        payload = response.json()
    except ValueError as error:
        raise HTTPException(
            status_code=502,
            detail="Invalid response from coach positioning provider.",
        ) from error

    data = payload.get("data") if isinstance(payload, dict) else None
    if (
        not isinstance(payload, dict)
        or payload.get("success") is not True
        or not isinstance(data, dict)
        or not isinstance(data.get("rake"), list)
    ):
        raise HTTPException(
            status_code=502,
            detail="Coach positioning data is incomplete.",
        )

    _write_cache(number, station, payload)

    return {
        **payload,
        "triplyCache": {
            "hit": False,
            "expiresAt": (datetime.now(UTC) + CACHE_TTL).isoformat(),
        },
    }
