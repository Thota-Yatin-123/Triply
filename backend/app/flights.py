import re
import threading
import time
from datetime import UTC, date, datetime
from typing import Annotated, Any

import httpx
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.auth import get_current_user
from app.core.config import settings

router = APIRouter(prefix="/flights", tags=["flights"])

CurrentUser = Annotated[dict[str, Any], Depends(get_current_user)]

OAG_URL = "https://api.oag.com/flight-instances/"
CACHE: dict[str, tuple[float, dict[str, Any]]] = {}
CACHE_LOCK = threading.Lock()


def _validate(carrier: str, number: str, departure_date: date):
    carrier = carrier.strip().upper()
    number = number.strip()

    if not re.fullmatch(r"[A-Z0-9]{2,3}", carrier):
        raise HTTPException(status_code=400, detail="Invalid airline code.")

    if not re.fullmatch(r"[0-9]{1,5}[A-Z]?", number):
        raise HTTPException(status_code=400, detail="Invalid flight number.")

    return carrier, number, departure_date


def _status_updated_at(item: dict[str, Any]) -> datetime:
    value = item.get("updatedAt") or ""
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=UTC)
        return parsed.astimezone(UTC)
    except (ValueError, TypeError, AttributeError):
        return datetime.min.replace(tzinfo=UTC)


def _latest_status(details: Any) -> dict[str, Any]:
    if not isinstance(details, list):
        return {}

    valid = [item for item in details if isinstance(item, dict)]
    if not valid:
        return {}

    return max(valid, key=_status_updated_at)


def _latest_actual_time(details: Any, section: str) -> Any:
    """Return the newest non-empty actual time across all status updates."""
    if not isinstance(details, list):
        return None

    valid = [item for item in details if isinstance(item, dict)]
    valid.sort(key=_status_updated_at, reverse=True)

    for item in valid:
        event = item.get(section)
        if not isinstance(event, dict):
            continue

        actual = event.get("actualTime")
        if actual not in (None, "", {}):
            return actual

    return None


def _airport(data: Any) -> dict[str, Any]:
    data = data if isinstance(data, dict) else {}
    airport = data.get("airport") or {}
    city = data.get("city") or {}
    return {
        "code": airport.get("iata"),
        "name": airport.get("name"),
        "cityName": city.get("name") if isinstance(city, dict) else None,
        "icao": airport.get("icao"),
        "country": (data.get("country") or {}).get("code"),
        "scheduledTerminal": data.get("terminal"),
        "date": data.get("date") or {},
        "time": data.get("time") or {},
    }


AIRPORT_DATA_URL = "https://api.freeairportdb.com/v1/airports"
AIRPORT_CACHE: dict[str, tuple[float, dict[str, Any]]] = {}


def _lookup_airport(code: str) -> dict[str, Any]:
    code = code.strip().upper()
    if not code:
        return {}

    now = time.monotonic()

    with CACHE_LOCK:
        cached = AIRPORT_CACHE.get(code)
        if cached and cached[0] > now:
            return cached[1]

    details: dict[str, Any] = {}

    try:
        response = httpx.get(
            f"{AIRPORT_DATA_URL}/{code}",
            headers={"Accept": "application/json"},
            timeout=5,
        )
        response.raise_for_status()
        payload = response.json()
        data = payload.get("data") if isinstance(payload, dict) else None

        if isinstance(data, dict) and (
            str(data.get("iata") or "").upper() == code
            or str(data.get("icao") or "").upper() == code
        ):
            details = data

    except (httpx.HTTPError, ValueError, TypeError):
        pass

    # Cache successful lookups for 30 days; failures for 5 minutes.
    ttl = 30 * 24 * 60 * 60 if details else 5 * 60

    with CACHE_LOCK:
        AIRPORT_CACHE[code] = (now + ttl, details)

    return details


def _enrich_airport(airport: dict[str, Any]) -> None:
    details = _lookup_airport(str(airport.get("code") or ""))

    if not airport.get("name"):
        airport["name"] = details.get("name")

    if not airport.get("cityName"):
        airport["cityName"] = details.get("municipality")

    if not airport.get("country"):
        airport["country"] = details.get("country_code")


def _normalise(flight: dict[str, Any]) -> dict[str, Any]:
    departure = flight.get("departure") or {}
    arrival = flight.get("arrival") or {}
    status = _latest_status(flight.get("statusDetails"))

    status_departure = status.get("departure") or {}
    status_arrival = status.get("arrival") or {}

    dep_est = status_departure.get("estimatedTime") or {}
    dep_actual = _latest_actual_time(
        flight.get("statusDetails"), "departure"
    ) or {}
    arr_est = status_arrival.get("estimatedTime") or {}
    arr_actual = _latest_actual_time(
        flight.get("statusDetails"), "arrival"
    ) or {}

    diversion = status_arrival.get("diversionAirport") or status.get("diversionAirport")

    return {
        "carrier": {
            "iata": (flight.get("carrier") or {}).get("iata"),
            "icao": (flight.get("carrier") or {}).get("icao"),
        },
        "flightNumber": flight.get("flightNumber"),
        "route": {
            "departure": _airport(departure),
            "arrival": _airport(arrival),
        },
        "status": {
            "state": status.get("state"),
            "updatedAt": status.get("updatedAt"),
            "departure": {
                "estimated": dep_est,
                "actual": dep_actual,
                "terminal": status_departure.get("actualTerminal"),
                "gate": status_departure.get("gate"),
                "checkInCounter": status_departure.get("checkInCounter"),
            },
            "arrival": {
                "estimated": arr_est,
                "actual": arr_actual,
                "terminal": status_arrival.get("actualTerminal"),
                "baggage": status_arrival.get("baggage"),
            },
            "aircraft": status.get("equipment") or {},
            "diversionAirport": diversion,
        },
    }


@router.get("/{carrier}/{number}")
def get_flight(
    carrier: str,
    number: str,
    departure_date: Annotated[date, Query()],
    user: CurrentUser,
) -> dict[str, Any]:
    carrier, number, departure_date = _validate(carrier, number, departure_date)

    if not settings.oag_flight_info_api_key:
        raise HTTPException(
            status_code=503,
            detail="Flight tracking is not configured.",
        )

    cache_key = f"{carrier}:{number}:{departure_date.isoformat()}"
    now = time.monotonic()

    with CACHE_LOCK:
        cached = CACHE.get(cache_key)
        if cached and cached[0] > now:
            return {**cached[1], "cache": {"hit": True}}

    params = {
        "version": "v2",
        "DepartureDateTime": departure_date.isoformat(),
        "CarrierCode": carrier,
        "FlightNumber": int(re.match(r"[0-9]+", number).group()),
        "CodeType": "IATA",
        "Content": "Status",
        "Limit": 10,
    }

    try:
        response = httpx.get(
            OAG_URL,
            params=params,
            headers={
                "Subscription-Key": settings.oag_flight_info_api_key,
                "Accept": "application/json",
            },
            timeout=25,
        )
    except httpx.TimeoutException as error:
        raise HTTPException(
            status_code=504, detail="Flight data request timed out."
        ) from error
    except httpx.HTTPError as error:
        raise HTTPException(
            status_code=502, detail="Flight data service is unavailable."
        ) from error

    if response.status_code == 401 or response.status_code == 403:
        raise HTTPException(
            status_code=502, detail="Flight data provider authentication failed."
        )
    if response.status_code == 429:
        raise HTTPException(
            status_code=503, detail="Flight data provider rate limit reached."
        )
    if response.status_code >= 400:
        raise HTTPException(
            status_code=502, detail="Flight data provider returned an error."
        )

    try:
        payload = response.json()
    except ValueError as error:
        raise HTTPException(
            status_code=502, detail="Invalid flight data response."
        ) from error

    flights = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(flights, list):
        raise HTTPException(status_code=502, detail="Incomplete flight data response.")

    if not flights:
        raise HTTPException(status_code=404, detail="Flight not found.")

    flight = next(
        (
            item
            for item in flights
            if str(item.get("flightNumber"))
            == number.rstrip("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        ),
        flights[0],
    )

    normalised = _normalise(flight)
    route = normalised.get("route") or {}

    for endpoint in ("departure", "arrival"):
        airport = route.get(endpoint)
        if isinstance(airport, dict):
            _enrich_airport(airport)

    result = {
        "flight": normalised,
        "source": "OAG",
        "cache": {"hit": False},
    }

    # Flight status, especially actual arrival, can change for past flights.
    # Keep status responses short-lived instead of caching historical flights
    # for 24 hours.
    ttl = 300

    with CACHE_LOCK:
        CACHE[cache_key] = (now + ttl, result)

    return result
