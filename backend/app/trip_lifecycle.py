import logging
import re
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
from fastapi import APIRouter, Header, HTTPException

from app.core.config import settings
from app.flights import OAG_URL, _latest_actual_time

router = APIRouter(prefix="/internal/trips", tags=["trip-lifecycle"])

TIMEOUT = 25
logger = logging.getLogger(__name__)


def _headers() -> dict[str, str]:
    key = settings.supabase_service_role_key
    if not key:
        raise RuntimeError("Supabase service-role key is not configured.")

    return {
        "apikey": key,
        "Authorization": f"Bearer {key}",
        "Content-Type": "application/json",
        "Prefer": "return=representation",
    }


def _timestamp(value: Any) -> datetime | None:
    """Accept only complete ISO timestamps with an explicit timezone."""
    if not isinstance(value, str):
        return None

    raw = value.strip()
    if not re.search(r"T.*(?:Z|[+-]\d{2}:\d{2})$", raw):
        return None

    try:
        parsed = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    except ValueError:
        return None

    if parsed.tzinfo is None:
        return None

    return parsed.astimezone(UTC)


def _actual_arrival(status: dict[str, Any]) -> datetime | None:
    arrival = status.get("arrival") or {}
    actual = arrival.get("actualTime")

    if isinstance(actual, str):
        return _timestamp(actual)

    if not isinstance(actual, dict):
        return None

    # OAG can return a flat timestamp or nested inGate/onGround timestamps.
    # Prefer inGate because it represents arrival at the gate.
    candidates = [
        actual,
        actual.get("inGate"),
        actual.get("onGround"),
    ]

    for candidate in candidates:
        if isinstance(candidate, str):
            parsed = _timestamp(candidate)
        elif isinstance(candidate, dict):
            parsed = (
                _timestamp(candidate.get("utc"))
                or _timestamp(candidate.get("local"))
            )
        else:
            parsed = None

        if parsed is not None:
            return parsed

    return None


def _flight_identity(trip: dict[str, Any]) -> tuple[str, str] | None:
    service = str(trip.get("service_number") or "").strip().upper()
    match = re.match(r"^([A-Z0-9]{2,3})\s*[- ]?\s*(\d{1,5}[A-Z]?)$", service)

    if not match:
        return None

    carrier = match.group(1)
    number = match.group(2)

    stored_carrier = str(trip.get("carrier") or "").strip().upper()
    if (
        re.fullmatch(r"[A-Z0-9]{2,3}", stored_carrier)
        and stored_carrier != carrier
    ):
        return None

    return carrier, number


def _same_flight(
    flight: dict[str, Any],
    trip: dict[str, Any],
    departure: datetime,
    carrier: str,
    number: str,
) -> bool:
    if not isinstance(flight, dict):
        return False

    returned_number = str(flight.get("flightNumber") or "").upper()
    returned_digits = re.match(r"^0*(\d+)", returned_number)
    expected_digits = re.match(r"^0*(\d+)", number)

    if not returned_digits or not expected_digits:
        return False

    if returned_digits.group(1) != expected_digits.group(1):
        return False

    returned_carrier = flight.get("carrier") or {}
    if str(returned_carrier.get("iata") or "").upper() != carrier:
        return False

    origin = flight.get("departure") or {}
    destination = flight.get("arrival") or {}
    origin_airport = origin.get("airport") or {}
    destination_airport = destination.get("airport") or {}

    if str(origin_airport.get("iata") or "").upper() != str(
        trip.get("from_code") or ""
    ).upper():
        return False

    if str(destination_airport.get("iata") or "").upper() != str(
        trip.get("to_code") or ""
    ).upper():
        return False

    departure_date = origin.get("date") or {}
    departure_time = origin.get("time") or {}

    if not isinstance(departure_date, dict):
        return False
    if not isinstance(departure_time, dict):
        return False

    # OAG supplies departure date and time separately.
    # Combine their UTC values into a complete timestamp.
    date_utc = departure_date.get("utc")
    time_utc = departure_time.get("utc")

    if not date_utc or not time_utc:
        return False

    provider_departure = _timestamp(f"{date_utc}T{time_utc}+00:00")

    if provider_departure is None:
        return False

    return abs((provider_departure - departure).total_seconds()) <= 18 * 3600


def _oag_flight(
    client: httpx.Client,
    trip: dict[str, Any],
) -> datetime | None:
    identity = _flight_identity(trip)
    departure_raw = trip.get("departure")

    if not identity or not isinstance(departure_raw, str):
        return None

    try:
        departure = datetime.fromisoformat(
            departure_raw.replace("Z", "+00:00")
        )
    except ValueError:
        return None

    if departure.tzinfo is None:
        departure = departure.replace(tzinfo=UTC)

    departure = departure.astimezone(UTC)
    carrier, number = identity
    numeric_number = re.match(r"\d+", number)

    if not numeric_number:
        return None

    # Search nearby calendar dates because a local departure date can differ
    # from the UTC date stored in the trip.
    dates = [
        departure.date(),
        departure.date() - timedelta(days=1),
        departure.date() + timedelta(days=1),
    ]

    for flight_date in dates:
        params = {
            "version": "v2",
            "DepartureDateTime": flight_date.isoformat(),
            "CarrierCode": carrier,
            "FlightNumber": int(numeric_number.group()),
            "CodeType": "IATA",
            "Content": "Status",
            "Limit": 10,
        }

        try:
            response = client.get(
                OAG_URL,
                params=params,
                headers={
                    "Subscription-Key": settings.oag_flight_info_api_key or "",
                    "Accept": "application/json",
                },
            )
            response.raise_for_status()
            payload = response.json()
        except (httpx.HTTPError, ValueError):
            continue

        flights = payload.get("data") if isinstance(payload, dict) else None
        if not isinstance(flights, list):
            continue

        for flight in flights:
            if not _same_flight(
                flight, trip, departure, carrier, number
            ):
                continue

            actual_time = _latest_actual_time(
                flight.get("statusDetails"), "arrival"
            )
            actual = _actual_arrival(
                {"arrival": {"actualTime": actual_time}}
            )

            if actual is not None and actual <= datetime.now(UTC) + timedelta(
                minutes=5
            ):
                return actual

    return None


def refresh_actual_arrivals() -> dict[str, int]:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise RuntimeError("Supabase service configuration is incomplete.")

    if not settings.oag_flight_info_api_key:
        return {"scanned": 0, "updated": 0}

    now = datetime.now(UTC)
    url = f"{settings.supabase_url.rstrip('/')}/rest/v1/trips"

    response = httpx.get(
        url,
        params={
            "select": (
                "id,transport,carrier,service_number,departure,"
                "from_code,to_code,status,actual_arrival_at"
            ),
            "transport": "eq.flight",
            "status": "in.(upcoming,ongoing)",
            "actual_arrival_at": "is.null",
            "and": (
                f"(departure.gte.{(now - timedelta(days=30)).isoformat()},"
                f"departure.lte.{now.isoformat()})"
            ),
            "order": "departure.asc",
            "limit": "20",
        },
        headers=_headers(),
        timeout=TIMEOUT,
    )
    response.raise_for_status()

    trips = response.json()
    if not isinstance(trips, list):
        raise RuntimeError("Supabase returned an invalid trip list.")

    updated = 0

    with httpx.Client(timeout=TIMEOUT) as client:
        for trip in trips:
            if not isinstance(trip, dict) or not trip.get("id"):
                continue

            actual = _oag_flight(client, trip)
            if actual is None:
                continue

            saved = httpx.patch(
                url,
                params={
                    "id": f"eq.{trip['id']}",
                    "actual_arrival_at": "is.null",
                    "status": "in.(upcoming,ongoing)",
                    "select": "id",
                },
                headers=_headers(),
                json={"actual_arrival_at": actual.isoformat()},
            )
            saved.raise_for_status()

            rows = saved.json()
            updated += len(rows) if isinstance(rows, list) else 0

    return {"scanned": len(trips), "updated": updated}


def complete_arrived_trips() -> dict[str, Any]:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise RuntimeError("Supabase service configuration is incomplete.")

    cutoff = datetime.now(UTC).isoformat()
    url = f"{settings.supabase_url.rstrip('/')}/rest/v1/trips"

    response = httpx.patch(
        url,
        params={
            "actual_arrival_at": f"lte.{cutoff}",
            "status": "in.(upcoming,ongoing)",
            "select": "id",
        },
        headers=_headers(),
        json={"status": "completed"},
        timeout=TIMEOUT,
    )
    response.raise_for_status()

    rows = response.json()
    return {
        "completed": len(rows) if isinstance(rows, list) else 0,
        "checked_at": datetime.now(UTC).isoformat(),
    }


@router.post("/lifecycle-check")
def lifecycle_check(
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    secret = settings.trip_lifecycle_secret
    if not secret:
        raise HTTPException(
            status_code=503,
            detail="Trip lifecycle automation is not configured.",
        )

    if authorization != f"Bearer {secret}":
        raise HTTPException(status_code=401, detail="Unauthorized.")

    try:
        arrivals = refresh_actual_arrivals()
        completed = complete_arrived_trips()
        return {**arrivals, **completed}
    except (httpx.HTTPError, RuntimeError) as error:
        logger.exception(
            "Trip lifecycle update failed (%s).",
            type(error).__name__,
        )
        raise HTTPException(
            status_code=502,
            detail="Trip lifecycle update failed.",
        ) from error
