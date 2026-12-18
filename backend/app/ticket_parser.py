import contextlib
import re
from datetime import datetime
from typing import Any

LABELS = {
    "passenger": (
        "Passenger Name", "Passenger", "Traveller Name", "Traveler Name",
        "PAX Name", "PAX", "Traveller", "Traveler",
    ),
    "operator": (
        "Airline", "Operated By", "Carrier", "Railway",
        "Train Operator", "Bus Operator", "Operator",
    ),
    "service_number": (
        "Flight Number", "Flight No", "Train Number",
        "Train No.", "Train No", "Bus Number", "Bus No", "Service Number",
        "Service No", "Trip Number",
    ),
    "origin": (
        "Departure Airport", "Departure Station", "Boarding Station", "Boarding Point",
        "Board At", "From", "Origin", "Source",
    ),
    "boarding_point": ("Boarding Point", "Boarding At", "Board At"),
    "dropping_point": ("Dropping Point", "Drop Point", "Drop At"),
    "destination": (
        "Arrival Airport", "Arrival Station", "Destination Station", "Drop Point",
        "Drop At", "To", "Destination",
    ),
    "departure": (
        "Departure Date and Time", "Departure Date & Time",
        "Journey Date", "Date of Journey", "Travel Date",
        "Departure Date", "Departure", "Boarding Date",
    ),
    "date": ("Departure Date", "Date of Travel", "Travel Date", "Journey Date"),
    "time": ("Departure Time", "Boarding Time", "Travel Time"),
    "booking_reference": (
        "Booking Reference", "Booking Ref", "Booking ID",
        "PNR Number", "PNR", "Reservation Number",
        "Reservation Code", "Confirmation Number",
    ),
    "seat": ("Seat Number", "Seat No", "Seat"),
    "train_name": ("Train Name",),
    "travel_class": ("Travel Class", "Class"),
    "coach": ("Coach Number", "Coach No", "Coach"),
    "berth": ("Berth Number", "Berth No", "Berth"),
}


def _find_label(text: str, labels: tuple[str, ...]) -> str | None:
    alternatives = "|".join(
        re.escape(label) for label in sorted(labels, key=len, reverse=True)
    )
    pattern = re.compile(
        rf"^\s*(?:{alternatives})\s*[:#\-]\s*(.+?)\s*$",
        re.IGNORECASE,
    )

    for line in text.splitlines():
        match = pattern.match(line)
        if match:
            value = match.group(1).strip(" :-#\t")
            if value:
                return value
    return None


def _parse_departure(
    value: str | None,
    date: str | None,
    time: str | None,
) -> str | None:
    candidates = []

    if value and time and not re.search(
        r"\b(?:AM|PM|\d{1,2}:\d{2})\b", value, re.IGNORECASE
    ):
        candidates.append(f"{value} {time}")

    if date and time:
        candidates.append(f"{date} {time}")

    if value:
        candidates.append(value)

    if date and date != value:
        candidates.append(date)

    formats = (
        "%Y-%m-%d %I:%M %p",
        "%Y-%m-%d %H:%M",
        "%d %B %Y, %I:%M %p",
        "%d %b %Y, %I:%M %p",
        "%d %B %Y %I:%M %p",
        "%d %b %Y %I:%M %p",
        "%d %B %Y %H:%M",
        "%d %b %Y %H:%M",
        "%a, %d %b %Y %H:%M",
        "%a %d %b %Y %H:%M",
        "%Y-%m-%d %H:%M",
        "%Y-%m-%dT%H:%M",
        "%d/%m/%Y %H:%M",
        "%d-%m-%Y %H:%M",
        "%d/%m/%Y %I:%M %p",
        "%d-%m-%Y %I:%M %p",
        "%B %d, %Y %I:%M %p",
        "%b %d, %Y %I:%M %p",
        "%d %B %Y",
        "%d %b %Y",
        "%Y-%m-%d",
        "%d/%m/%Y",
        "%d-%m-%Y",
        "%B %d, %Y",
        "%b %d, %Y",
    )

    for candidate in candidates:
        candidate = re.sub(r"\s+", " ", candidate.strip())
        candidate = re.sub(r"\s*[|•]\s*", " ", candidate)

        for date_format in formats:
            try:
                return datetime.strptime(candidate, date_format).isoformat()
            except ValueError:
                continue

    return None


def _extract_code(value: str | None) -> tuple[str | None, str | None]:
    if not value:
        return None, None

    match = re.search(r"\(([A-Z0-9]{3,5})\)", value)
    if not match:
        return value.strip(), None

    code = match.group(1)
    name = value.replace(match.group(0), "").strip().strip("- ,")
    return name or None, code



def parse_ticket(text: str) -> dict[str, Any]:
    normalized = text.replace("\r\n", "\n").replace("\r", "\n")
    normalized = re.sub(r"[ \t]+", " ", normalized)

    passenger = _find_label(normalized, LABELS["passenger"])
    operator = _find_label(normalized, LABELS["operator"])
    service_number = _find_label(normalized, LABELS["service_number"])
    if not service_number:
        flight_match = re.search(
            r"^\s*Flight\s*[:#]\s*([A-Z0-9]{1,3}\s*\d{2,5})\s*$",
            normalized,
            re.IGNORECASE | re.MULTILINE,
        )
        if flight_match:
            service_number = flight_match.group(1).strip()
    origin_raw = _find_label(normalized, LABELS["origin"])
    destination_raw = _find_label(normalized, LABELS["destination"])
    boarding_point = _find_label(normalized, LABELS["boarding_point"])
    dropping_point = _find_label(normalized, LABELS["dropping_point"])

    departure_raw = _find_label(normalized, LABELS["departure"])
    date_raw = _find_label(normalized, LABELS["date"])
    time_raw = _find_label(normalized, LABELS["time"])

    booking_reference = _find_label(
        normalized, LABELS["booking_reference"]
    )
    seat = _find_label(normalized, LABELS["seat"])
    train_name = _find_label(normalized, LABELS["train_name"])
    travel_class = _find_label(normalized, LABELS["travel_class"])
    coach = _find_label(normalized, LABELS["coach"])
    berth = _find_label(normalized, LABELS["berth"])

    origin, origin_code = _extract_code(origin_raw)
    destination, destination_code = _extract_code(destination_raw)

    departure = _parse_departure(departure_raw, date_raw, time_raw)

    if booking_reference:
        booking_reference = re.split(
            r"\s", booking_reference.strip()
        )[0].upper()

    if seat:
        seat = seat.strip()

    transport_type = "unknown"

    if re.search(
        r"\b(bus|bus service|bus operator|bus ticket)\b",
        normalized,
        re.IGNORECASE,
    ):
        transport_type = "bus"
    elif re.search(
        r"\b(flight|airline|boarding pass|airport|airways)\b",
        normalized,
        re.IGNORECASE,
    ):
        transport_type = "flight"
    elif re.search(
        r"\b(train|railway|rail|platform|wagon)\b",
        normalized,
        re.IGNORECASE,
    ):
        transport_type = "train"

    result = {
        "transport_type": transport_type,
        "passenger": passenger,
        "operator": operator,
        "service_number": service_number,
        "origin": origin,
        "origin_code": origin_code,
        "destination": destination,
        "boarding_point": boarding_point,
        "dropping_point": dropping_point,
        "destination_code": destination_code,
        "departure": departure,
        "booking_reference": booking_reference,
        "seat": seat,
        "train_name": train_name,
        "travel_class": travel_class,
        "coach": coach,
        "berth": berth,
    }


    return result
