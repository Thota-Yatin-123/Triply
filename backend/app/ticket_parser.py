"""Turn the plain text of a ticket into structured trip details.

Design rules
------------
* Nothing is invented. A field is only filled when the ticket text contains it
  in a recognisable form; otherwise it is ``None``.
* Layouts differ a lot between airlines, railways and bus apps, so every field
  is looked up through several strategies (see ``_find``):

  1. ``Label: value`` on one line (``:``, ``-``, ``#`` or a wide gap),
  2. ``Label`` on one line with the value on one of the next lines,
  3. a row of labels followed by a row of values (table-like PDFs),
  4. a few safe pattern fallbacks (``BLR -> DEL``, ``CNF/B2/35/LOWER`` ...).

* Every value goes through a validator, so a stray word that happens to follow
  a label cannot become a passenger name, seat or reference number.
"""

import re
from collections.abc import Callable
from datetime import date
from functools import cache
from typing import Any

from app.ticket_reference import AIRLINE_BY_CODE, AIRLINE_CODES, AIRPORT_CITIES

FLIGHT = "flight"
TRAIN = "train"
BUS = "bus"
UNKNOWN = "unknown"

MAX_TEXT_LENGTH = 200_000
_MAX_LINE_LENGTH = 300

Validator = Callable[[str], str | None]

# --------------------------------------------------------------------------
# Labels
# --------------------------------------------------------------------------

LABELS: dict[str, tuple[str, ...]] = {
    "passenger": (
        "Passenger Name",
        "Name of Passenger",
        "Passenger",
        "Traveller Name",
        "Traveler Name",
        "Traveller",
        "Traveler",
        "PAX Name",
        "PAX",
        "Customer Name",
        "Guest Name",
        "Name",
    ),
    "operator": (
        "Airline Name",
        "Airline",
        "Operated By",
        "Operating Carrier",
        "Carrier",
        "Railway",
        "Train Operator",
        "Bus Operator",
        "Operator Name",
        "Operator",
    ),
    "flight_number": (
        "Flight Number",
        "Flight No.",
        "Flight No",
        "Flight #",
        "Flight",
        "Flt No.",
        "Flt No",
        "Flt",
    ),
    "train_number": (
        "Train Number",
        "Train No.",
        "Train No",
        "Train #",
    ),
    "train_number_and_name": (
        "Train No./Name",
        "Train No. / Name",
        "Train No/Name",
        "Train No & Name",
        "Train No. & Name",
        "Train Number/Name",
        "Train Details",
        "Train",
    ),
    "bus_number": (
        "Bus Number",
        "Bus No.",
        "Bus No",
        "Bus Service No",
        "Service Number",
        "Service No.",
        "Service No",
        "Trip Number",
        "Trip No",
        "Vehicle Number",
        "Vehicle No",
    ),
    "origin": (
        "Departure Airport",
        "Departure Station",
        "Departing From",
        "Booked From",
        "Departs From",
        "Depart From",
        "Source Station",
        "Origin Station",
        "From Station",
        "From City",
        "Source",
        "Origin",
        "From",
    ),
    "boarding_place": (
        "Boarding Station",
        "Boarding Point",
        "Boarding Place",
        "Boarding At",
        "Boarding From",
        "Board At",
        "Pick-up Point",
        "Pickup Point",
    ),
    "destination": (
        "Arrival Airport",
        "Arrival Station",
        "Arriving At",
        "Arrives At",
        "Arrive At",
        "Destination Station",
        "Destination",
        "To Station",
        "To City",
        "Reservation Upto",
        "Reserved Upto",
        "To",
    ),
    "dropping_place": (
        "Dropping Point",
        "Drop Point",
        "Dropping At",
        "Drop At",
        "Drop-off Point",
        "Drop Off Point",
        "Dropoff Point",
        "Drop Off",
    ),
    "departure_datetime": (
        "Departure Date and Time",
        "Departure Date & Time",
        "Scheduled Departure",
        "Departure Time",
        "Departure",
        "Departs",
        "Departing",
        "Dep Time",
        "Dep",
        "STD",
        "ETD",
    ),
    "date": (
        "Date of Journey",
        "Journey Date",
        "Date of Departure",
        "Departure Date",
        "Date of Travel",
        "Travel Date",
        "Flight Date",
        "Boarding Date",
        "Date",
    ),
    "time": (
        "Departure Time",
        "Dep Time",
        "Travel Time",
        "Time of Departure",
    ),
    "boarding_time": ("Boarding Time", "Boarding Starts", "Boarding", "Boards"),
    "booking_reference": (
        "Booking Reference",
        "Booking Ref.",
        "Booking Ref",
        "Booking ID",
        "Booking Id",
        "Booking Code",
        "Booking Number",
        "Booking No.",
        "Booking No",
        "PNR Number",
        "PNR No.",
        "PNR No",
        "PNR",
        "Confirmation Number",
        "Confirmation No",
        "Confirmation Code",
        "Reservation Number",
        "Reservation Code",
        "Reservation No",
        "Record Locator",
    ),
    # Only meaningful as a booking reference on bus tickets (on a flight it is
    # the 13-digit e-ticket number, which is not the PNR).
    "bus_reference": ("Ticket Number", "Ticket No.", "Ticket No", "Ticket ID", "TIN"),
    "seat": (
        "Seat Number",
        "Seat Numbers",
        "Seat No.",
        "Seat No",
        "Seat(s)",
        "Seats",
        "Seat",
    ),
    "train_name": ("Train Name",),
    "travel_class": (
        "Travel Class",
        "Class of Travel",
        "Cabin Class",
        "Cabin",
        "Class",
    ),
    "coach": ("Coach Number", "Coach No.", "Coach No", "Coach"),
    "berth": ("Berth Number", "Berth No.", "Berth No", "Berth"),
    "gate": ("Boarding Gate", "Gate"),
    "terminal": ("Departure Terminal", "Dep Terminal", "Terminal"),
}

# Labels that never hold a value we extract but whose presence tells us that
# the next line is *not* the value of the label before it.
_EXTRA_LABELS: tuple[str, ...] = (
    "Arrival",
    "Arrives",
    "Arrival Time",
    "Arr Time",
    "Arr",
    "Sequence",
    "Seq",
    "Baggage",
    "Check-in Baggage",
    "Cabin Baggage",
    "Status",
    "Booking Status",
    "Quota",
    "Fare",
    "Total Fare",
    "Amount",
    "Gender",
    "Age",
    "Sex",
    "Duration",
    "Distance",
    "Ticket Type",
    "Issued On",
    "Date of Issue",
    "Booked On",
    "Payment",
    "Transaction ID",
    "Frequent Flyer",
    "Fare Basis",
    "Meal",
    "Bus Type",
    "Coach Type",
    "Passengers",
    "Contact",
    "Mobile",
    "Phone",
    "Email",
    "Terminal",
    "Gate",
    "Zone",
    "Group",
    "Mode",
)

_ALL_LABELS: tuple[str, ...] = tuple(
    sorted(
        {label for labels in LABELS.values() for label in labels} | set(_EXTRA_LABELS)
    )
)
_ALL_LABELS_LOWER = frozenset(
    re.sub(r"\s+", " ", label).lower().rstrip(".") for label in _ALL_LABELS
)

_JUNK_VALUES = frozenset(
    {
        "-",
        "--",
        "n/a",
        "na",
        "nil",
        "null",
        "none",
        "not available",
        "not applicable",
        "tbd",
        "tba",
        "unknown",
    }
)

# Labels too generic to trust when nothing says the text is a ticket.
_AMBIGUOUS_LABELS = frozenset({"name", "date", "class", "dep", "std", "etd", "pax"})


def _labels(key: str, transport: str) -> tuple[str, ...]:
    labels = LABELS[key]
    if transport == UNKNOWN:
        return tuple(
            label for label in labels if label.lower() not in _AMBIGUOUS_LABELS
        )
    return labels


# --------------------------------------------------------------------------
# Text normalisation
# --------------------------------------------------------------------------

_CONTROL = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
_ARROWS = re.compile(r"[ \t]*(?:-->|->|=>|→|⟶|➔|➜|➝|➞|➡|⇒|✈|»|›)[ \t]*")


def _normalize(text: str) -> list[str]:
    """Split ticket text into clean, non-empty lines."""
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    text = text.replace("\u00a0", " ").replace("\u200b", "").replace("\ufeff", "")
    text = _CONTROL.sub(" ", text)
    text = _ARROWS.sub(" -> ", text)

    lines: list[str] = []
    for raw in text.split("\n"):
        line = re.sub(r" {3,}", "  ", raw.replace("\t", "  ")).strip()
        if line:
            lines.append(line[:_MAX_LINE_LENGTH])
    return lines


def _clean(value: str | None) -> str | None:
    if value is None:
        return None
    cleaned = re.sub(r"\s+", " ", value).strip(" :-–—#|\t")
    if not cleaned or cleaned.lower() in _JUNK_VALUES:
        return None
    return cleaned


@cache
def _label_re(labels: tuple[str, ...]) -> re.Pattern[str]:
    alternatives = "|".join(
        r"\s+".join(re.escape(word) for word in label.split())
        for label in sorted(labels, key=len, reverse=True)
    )
    return re.compile(rf"^(?:{alternatives})(?![A-Za-z0-9])", re.IGNORECASE)


_LABEL_TAIL_STRIP = " .:#-–—*"


def _after_label(line: str, pattern: re.Pattern[str]) -> tuple[str, bool] | None:
    """Return ``(rest_of_line, separator_was_explicit)`` when the line starts
    with the label, otherwise ``None``."""
    match = pattern.match(line)
    if match is None:
        return None
    tail = line[match.end() :]
    rest = tail.lstrip(_LABEL_TAIL_STRIP)
    between = tail[: len(tail) - len(rest)]
    explicit = not rest or any(char in between for char in ":#-–—") or len(between) >= 2
    return re.sub(r"\s+", " ", rest).strip(), explicit


_ALL_LABELS_RE = _label_re(_ALL_LABELS)


def _starts_with_label(line: str) -> bool:
    parsed = _after_label(line, _ALL_LABELS_RE)
    return parsed is not None and parsed[1]


def _is_exact_label(cell: str) -> bool:
    normalized = re.sub(r"\s+", " ", cell).strip(" :").lower().rstrip(".")
    return normalized in _ALL_LABELS_LOWER


def _expand_columns(lines: list[str]) -> list[str]:
    """Turn a row of labels plus a row of values into ``Label: value`` lines.

    Some PDFs lay tickets out as a table; the text then comes out as
    ``Flight  Date  Seat`` followed by ``AI 503  22 Dec 2026  21C``.
    """
    result: list[str] = []
    index = 0
    while index < len(lines):
        cells = re.split(r"\s{2,}", lines[index])
        if (
            len(cells) >= 2
            and index + 1 < len(lines)
            and all(_is_exact_label(cell) for cell in cells)
        ):
            values = re.split(r"\s{2,}", lines[index + 1])
            if len(values) == len(cells):
                for label, value in zip(cells, values, strict=True):
                    result.append(f"{label.strip(' :')}: {value}")
                index += 2
                continue
        result.append(lines[index])
        index += 1
    return result


def _split_packed(lines: list[str]) -> list[str]:
    """Split ``Label: value   Label: value`` lines into separate lines.

    Only lines where at least two segments start with a known label are split,
    so a value that merely contains a double space (common in OCR output) is
    left alone.
    """
    result: list[str] = []
    for line in lines:
        segments = [part for part in re.split(r"\s{2,}", line) if part]
        if (
            len(segments) >= 2
            and sum(1 for part in segments if _starts_with_label(part)) >= 2
        ):
            result.extend(segments)
        else:
            result.append(line)
    return result


# --------------------------------------------------------------------------
# Generic label lookup
# --------------------------------------------------------------------------


def _find(
    lines: list[str],
    labels: tuple[str, ...],
    validate: Validator | None = None,
    *,
    loose: bool = False,
    lookahead: int = 2,
) -> str | None:
    """Find the value of the first matching label.

    ``loose`` additionally accepts ``Label value`` (single space) but only
    when ``validate`` is given and accepts the value.
    """
    pattern = _label_re(labels)
    check = validate or _clean

    for index, line in enumerate(lines):
        parsed = _after_label(line, pattern)
        if parsed is None:
            continue
        rest, explicit = parsed

        if rest:
            if not explicit and not (loose and validate is not None):
                continue
            value = check(rest)
            if value:
                return value
            continue

        for follow in lines[index + 1 : index + 1 + lookahead]:
            if _starts_with_label(follow):
                break
            value = check(follow)
            if value:
                return value
    return None


def _find_raw_values(
    lines: list[str], labels: tuple[str, ...], lookahead: int = 2
) -> tuple[list[str], bool]:
    """Value lines belonging to the first matching label (for places).

    The flag says whether the first value was on the label's own line.
    """
    pattern = _label_re(labels)
    for index, line in enumerate(lines):
        parsed = _after_label(line, pattern)
        if parsed is None:
            continue
        rest, explicit = parsed
        values: list[str] = []
        follow_count = lookahead
        if rest:
            if not explicit:
                continue
            values.append(rest)
            follow_count = 1
        for follow in lines[index + 1 : index + 1 + follow_count]:
            if _starts_with_label(follow):
                break
            values.append(follow)
        if values:
            return values, bool(rest)
    return [], False


# --------------------------------------------------------------------------
# Dates and times
# --------------------------------------------------------------------------

_MONTH = (
    r"(?P<mon>jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|"
    r"july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|"
    r"dec(?:ember)?)"
)
_MONTH_NUMBERS = {
    "jan": 1,
    "feb": 2,
    "mar": 3,
    "apr": 4,
    "may": 5,
    "jun": 6,
    "jul": 7,
    "aug": 8,
    "sep": 9,
    "oct": 10,
    "nov": 11,
    "dec": 12,
}

_DATE_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    (
        "ymd",
        re.compile(
            r"(?<!\d)(?P<y>20\d{2})[-/.](?P<m>\d{1,2})[-/.](?P<d>\d{1,2})(?!\d)"
        ),
    ),
    (
        "dmy",
        re.compile(
            r"(?<![\d.])(?P<d>\d{1,2})[-/.](?P<m>\d{1,2})[-/.](?P<y>20\d{2})(?!\d)"
        ),
    ),
    (
        "named",
        re.compile(
            r"(?<![\d])(?P<d>\d{1,2})(?:st|nd|rd|th)?[\s\-./,]*"
            + _MONTH
            + r"[a-z]*\.?[\s\-./,]*(?P<y>20\d{2})(?!\d)",
            re.IGNORECASE,
        ),
    ),
    (
        "named2",
        re.compile(
            r"(?<![\d])(?P<d>\d{1,2})(?:st|nd|rd|th)?[\-./]?"
            + _MONTH
            + r"[a-z]*[\-./]?(?P<y>\d{2})(?![\d:A-Za-z])",
            re.IGNORECASE,
        ),
    ),
    (
        "us_named",
        re.compile(
            _MONTH + r"[a-z]*\.?\s+(?P<d>\d{1,2})(?:st|nd|rd|th)?,?\s+"
            r"(?P<y>20\d{2})(?!\d)",
            re.IGNORECASE,
        ),
    ),
)

_PARTIAL_DATE = re.compile(
    r"(?<![\d])(?P<d>\d{1,2})(?:st|nd|rd|th)?[\s\-./]*" + _MONTH + r"[a-z]*\b",
    re.IGNORECASE,
)

_TIME = re.compile(
    r"(?<![\d:.])(?P<h>[01]?\d|2[0-3])\s?:\s?(?P<m>[0-5]\d)(?::[0-5]\d)?"
    r"(?:\s*(?P<ap>[ap]\.?m\.?))?(?![\d:])",
    re.IGNORECASE,
)
_TIME_HRS = re.compile(
    r"(?<!\d)(?P<h>[01]\d|2[0-3])(?P<m>[0-5]\d)\s*(?:hrs|hours)\b", re.IGNORECASE
)


def _build_date(kind: str, match: re.Match[str]) -> date | None:
    try:
        year = int(match.group("y"))
        if kind == "named2":
            year += 2000
        if kind in ("named", "named2", "us_named"):
            month = _MONTH_NUMBERS[match.group("mon")[:3].lower()]
            day = int(match.group("d"))
        else:
            month = int(match.group("m"))
            day = int(match.group("d"))
            # dd/mm/yyyy is the Indian default; swap only when it cannot be.
            if kind == "dmy" and month > 12 >= day:
                day, month = month, day
        return date(year, month, day)
    except (ValueError, KeyError):
        return None


def _find_date_with_position(text: str) -> tuple[date, int] | None:
    best: tuple[date, int] | None = None
    for kind, pattern in _DATE_PATTERNS:
        for match in pattern.finditer(text):
            built = _build_date(kind, match)
            if built is not None:
                if best is None or match.start() < best[1]:
                    best = (built, match.start())
                break
    return best


def _find_date(text: str) -> date | None:
    found = _find_date_with_position(text)
    return found[0] if found else None


def _find_time(text: str) -> tuple[int, int] | None:
    match = _TIME.search(text)
    if match:
        hour, minute = int(match.group("h")), int(match.group("m"))
        marker = (match.group("ap") or "").lower()
        if marker and 1 <= hour <= 12:
            hour = hour % 12 + (12 if marker.startswith("p") else 0)
        return hour, minute
    match = _TIME_HRS.search(text)
    if match:
        return int(match.group("h")), int(match.group("m"))
    return None


def _v_date_or_time(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned and (_find_date(cleaned) or _find_time(cleaned)):
        return cleaned
    return None


_WEEKDAY_PREFIX = re.compile(
    r"^(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?,?\s+", re.IGNORECASE
)


def _v_date_early(value: str) -> str | None:
    """A date at the very start of the value (used for single-space labels)."""
    cleaned = _clean(value)
    if not cleaned:
        return None
    body = _WEEKDAY_PREFIX.sub("", cleaned, count=1)
    found = _find_date_with_position(body)
    return cleaned if found and found[1] == 0 else None


def _v_partial_date(value: str) -> str | None:
    """A day and month without a year, at the start of the value."""
    cleaned = _clean(value)
    if not cleaned:
        return None
    body = _WEEKDAY_PREFIX.sub("", cleaned, count=1)
    return cleaned if _PARTIAL_DATE.match(body) else None


def _v_time_early(value: str) -> str | None:
    cleaned = _clean(value)
    if not cleaned:
        return None
    match = _TIME.match(cleaned) or _TIME_HRS.match(cleaned)
    return cleaned if match else None


def _v_time(value: str) -> str | None:
    cleaned = _clean(value)
    return cleaned if cleaned and _find_time(cleaned) else None


_DATE_NOISE = re.compile(
    r"issue|booked|booking date|date of booking|print|generated|transaction|"
    r"invoice|valid|"
    r"expir|check-?in|payment|updated|arriv|return|dob|birth|statement",
    re.IGNORECASE,
)


def _unique_document_date(lines: list[str]) -> tuple[date, str] | None:
    """The only date on the ticket (and its line), ignoring issue, booking and
    arrival lines."""
    found: dict[date, str] = {}
    for line in lines:
        if _DATE_NOISE.search(line):
            continue
        built = _find_date(line)
        if built is not None:
            found.setdefault(built, line)
    if len(found) != 1:
        return None
    only = next(iter(found.items()))
    return only[0], only[1]


def _resolve_departure(lines: list[str], transport: str) -> dict[str, str | None]:
    combined = _find(lines, _labels("departure_datetime", transport), _v_date_or_time)
    date_value = _find(
        lines, _labels("date", transport), _v_date_early, loose=True
    ) or _find(lines, _labels("date", transport), _v_date_or_time)
    time_value = _find(lines, _labels("time", transport), _v_time)
    boarding = _find(lines, _labels("boarding_time", transport), _v_time, loose=True)

    found_date: date | None = None
    found_time: tuple[int, int] | None = None
    for source in (combined, date_value):
        if source and found_date is None:
            found_date = _find_date(source)
    for source in (combined, time_value):
        if source and found_time is None:
            found_time = _find_time(source)

    # A flight's boarding time is *before* departure, so it never stands in
    # for it. Trains and buses list the boarding time as the departure time.
    if found_time is None and boarding and transport in (BUS, TRAIN):
        found_time = _find_time(boarding)

    if found_date is None and transport != UNKNOWN:
        unique = _unique_document_date(lines)
        if unique is not None:
            found_date = unique[0]
            if found_time is None:
                found_time = _find_time(unique[1])

    hint: str | None = None
    if found_date is None:
        partial_value = _find(
            lines, _labels("date", transport), _v_partial_date, loose=True
        )
        partial_source = " ".join(
            part for part in (combined, date_value, partial_value) if part
        )
        partial = _PARTIAL_DATE.search(partial_source)
        if partial:
            hint = partial.group(0).strip()
            if found_time is not None:
                hint += f" {found_time[0]:02d}:{found_time[1]:02d}"

    iso_date = found_date.isoformat() if found_date else None
    iso_time = f"{found_time[0]:02d}:{found_time[1]:02d}" if found_time else None

    departure: str | None = None
    if iso_date:
        # A date without a time keeps the long-standing midnight value;
        # ``departure_time`` stays ``None`` so callers can tell it is unknown.
        departure = f"{iso_date}T{iso_time or '00:00'}:00"

    boarding_clock = _find_time(boarding) if boarding else None
    return {
        "departure": departure,
        "departure_date": iso_date,
        "departure_time": iso_time,
        "departure_text": hint,
        "boarding_time": (
            f"{boarding_clock[0]:02d}:{boarding_clock[1]:02d}"
            if boarding_clock
            else None
        ),
    }


# --------------------------------------------------------------------------
# Field validators
# --------------------------------------------------------------------------

_FLIGHT_NUMBER = re.compile(
    r"(?:^|[\s(])(?P<code>[A-Z0-9]{2})\s?(?P<num>\d{1,4})[A-Z]?(?=$|[\s),|/])"
)


def _flight_number(value: str) -> str | None:
    for match in _FLIGHT_NUMBER.finditer(value.upper().strip()):
        code, number = match.group("code"), int(match.group("num"))
        if any(char.isalpha() for char in code) and number > 0:
            return f"{code} {number}"
    return None


def _split_train(value: str) -> tuple[str | None, str | None]:
    match = re.match(r"^\W*(\d{4,5})(?!\d)(.*)$", value.strip())
    if not match:
        return None, None
    name = _clean(match.group(2).lstrip(" /-–—:,"))
    if name and not re.search(r"[A-Za-z]{2}", name):
        name = None
    return match.group(1), name


def _train_number(value: str) -> str | None:
    return _split_train(value)[0]


def _bus_number(value: str) -> str | None:
    cleaned = _clean(value)
    if (
        cleaned
        and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9 /\-]{1,19}", cleaned)
        and any(char.isdigit() for char in cleaned)
    ):
        return cleaned
    return None


_NAME_STOPWORDS = frozenset(
    {
        "name",
        "passenger",
        "passengers",
        "male",
        "female",
        "age",
        "gender",
        "seat",
        "status",
        "coach",
        "berth",
        "quota",
        "class",
        "pnr",
        "details",
        "traveller",
        "traveler",
        "pax",
        "adult",
        "child",
        "infant",
        "number",
        "boarding",
        "pass",
        "ticket",
        "flight",
        "train",
        "bus",
    }
)
_TITLES = ("MR", "MRS", "MS", "MISS", "MSTR", "MASTER", "DR", "PROF")


_NAME_SHAPE = re.compile(r"[^\W\d_]+(?:[ .'\-]+[^\W\d_]+)*[ .]*")


def _passenger(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned is None or not 3 <= len(cleaned) <= 60:
        return None

    # Airline "SURNAME/GIVEN NAMES TITLE" -> "GIVEN NAMES SURNAME".
    if "/" in cleaned:
        parts = [part.strip() for part in cleaned.split("/")]
        if len(parts) != 2 or not all(parts):
            return None
        surname, given = parts
        words = given.split()
        if words and words[-1].upper().rstrip(".") in _TITLES:
            words = words[:-1]
        if not words:
            return None
        cleaned = " ".join([*words, surname])

    if _NAME_SHAPE.fullmatch(cleaned) is None or not cleaned[0].isupper():
        return None
    if all(word.lower().strip(".") in _NAME_STOPWORDS for word in cleaned.split()):
        return None
    return cleaned.strip()


_REFERENCE_STOPWORDS = frozenset(
    {
        "confirmed",
        "booking",
        "reference",
        "enquiry",
        "check",
        "online",
        "policy",
        "terms",
        "details",
        "status",
        "number",
        "please",
        "update",
        "updates",
    }
)


def _booking_reference(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned is None:
        return None
    token = re.split(r"\s", cleaned)[0].strip(" .,:;()#")
    if not re.fullmatch(r"[A-Za-z0-9]{5,12}", token):
        return None
    if token.lower() in _NAME_STOPWORDS | _REFERENCE_STOPWORDS:
        return None
    return token.upper()


def _train_booking_reference(value: str) -> str | None:
    cleaned = _clean(value)
    return cleaned if cleaned and re.fullmatch(r"\d{10}", cleaned) else None


def _irctc_pnr(lines: list[str]) -> str | None:
    pattern = _label_re(_labels("train_number_and_name", TRAIN))
    for index, line in enumerate(lines):
        if _after_label(line, pattern) is None:
            continue
        for candidate in lines[index + 1 : index + 4]:
            if _starts_with_label(candidate):
                break
            value = _train_booking_reference(candidate)
            if value:
                return value
    return None


def _seat(value: str) -> str | None:
    cleaned = _clean(re.sub(r"\(.*?\)", " ", value))
    if (
        cleaned
        and re.fullmatch(r"(?=.*\d)[A-Za-z0-9][A-Za-z0-9 ,/\-]{0,19}", cleaned)
        and not re.search(r"[A-Za-z]{4,}", cleaned)
    ):
        return cleaned
    return None


def _coach(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned and re.fullmatch(r"[A-Za-z]{1,2}\d{0,2}", cleaned):
        return cleaned.upper()
    return None


def _berth(value: str) -> str | None:
    cleaned = _clean(value)
    if (
        cleaned
        and re.fullmatch(r"[A-Za-z0-9 /()\-]{1,20}", cleaned)
        and (
            any(char.isdigit() for char in cleaned)
            or re.search(r"lower|middle|upper|side", cleaned, re.IGNORECASE)
        )
    ):
        return cleaned
    return None


def _travel_class(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned and len(cleaned) <= 30 and re.fullmatch(r"[A-Za-z0-9 ()/&\-]+", cleaned):
        return cleaned
    return None


def _gate(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned and re.fullmatch(r"[A-Za-z]?\d{1,3}[A-Za-z]?", cleaned):
        return cleaned.upper()
    return None


def _terminal(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned:
        cleaned = re.sub(r"^terminal\s*", "", cleaned, flags=re.IGNORECASE)
    if cleaned and re.fullmatch(r"[A-Za-z0-9]{1,3}", cleaned):
        return cleaned.upper()
    return None


def _operator(value: str) -> str | None:
    cleaned = _clean(value)
    if cleaned is None or len(cleaned) > 60 or ":" in cleaned:
        return None
    if _find_date(cleaned) or _find_time(cleaned) or cleaned.isdigit():
        return None
    if not re.search(r"[A-Za-z]{2}", cleaned):
        return None
    if _is_exact_label(cleaned):
        return None
    return cleaned


# --------------------------------------------------------------------------
# Places
# --------------------------------------------------------------------------

_PAREN_CODE = re.compile(r"\(\s*([A-Z0-9]{3,5})\s*\)")
_CODE_FIRST = re.compile(r"^([A-Z]{2,5})\s*[-–—/,:]\s*(.+)$")
_CODE_LAST = re.compile(r"^(.+?)\s*[-–—/,]\s*([A-Z]{2,5})$")


def _looks_like_place(name: str) -> bool:
    if not 2 <= len(name) <= 70 or len(name.split()) > 9:
        return False
    if len(re.findall(r"[^\W\d_]", name)) < 2:
        return False
    if _find_date(name) or _find_time(name) or ":" in name:
        return False
    return not _is_exact_label(name)


def _is_code(token: str, transport: str) -> bool:
    if transport == TRAIN:
        return re.fullmatch(r"[A-Z]{2,5}", token) is not None
    return re.fullmatch(r"[A-Z]{3}", token) is not None


def _split_place(value: str, transport: str) -> tuple[str | None, str | None]:
    """``(name, code)`` for one printed place."""
    text = _clean(value)
    if text is None:
        return None, None

    match = _PAREN_CODE.search(text)
    if match:
        name = _clean(text.replace(match.group(0), " "))
        return (name if name and _looks_like_place(name) else None), match.group(1)

    match = _CODE_FIRST.match(text)
    if match and _is_code(match.group(1), transport):
        name = _clean(match.group(2))
        if name and _looks_like_place(name):
            return name, match.group(1)

    match = _CODE_LAST.match(text)
    if match and _is_code(match.group(2), transport):
        name = _clean(match.group(1))
        if name and _looks_like_place(name):
            return name, match.group(2)

    if transport in (FLIGHT, UNKNOWN):
        match = re.match(r"^(.+?)\s+([A-Z]{3})$", text)
        if (
            match
            and match.group(2) in AIRPORT_CITIES
            and _looks_like_place(match.group(1))
        ):
            return _clean(match.group(1)), match.group(2)
        match = re.match(r"^([A-Z]{3})\s+(.+)$", text)
        if (
            match
            and match.group(1) in AIRPORT_CITIES
            and _looks_like_place(match.group(2))
        ):
            return _clean(match.group(2)), match.group(1)

    if transport in (TRAIN, FLIGHT) and _is_code(text, transport):
        return None, text
    if transport == UNKNOWN and text in AIRPORT_CITIES:
        return None, text

    return (text if _looks_like_place(text) else None), None


def _place_from_labels(
    lines: list[str], labels: tuple[str, ...], transport: str
) -> tuple[str | None, str | None]:
    values, inline = _find_raw_values(lines, labels)
    if not values:
        return None, None

    name, code = _split_place(values[0], transport)
    # Layouts like  "From / Bengaluru / BLR"  or  "From / BLR / Bengaluru".
    # A value written on the label's own line is never completed from the
    # next line, except by a bare airport code.
    for follow in values[1:]:
        follow_clean = _clean(follow)
        if follow_clean is None:
            continue
        if name and not code and re.fullmatch(r"\(?[A-Z]{3}\)?", follow_clean):
            code = follow_clean.strip("()")
            break
        if code and not name and not inline:
            follow_name, follow_code = _split_place(follow_clean, BUS)
            if follow_name and not follow_code and not _is_code(follow_name, transport):
                name = follow_name
                break
    return name, code


def _irctc_destination(
    lines: list[str], origin_code: str | None
) -> tuple[str | None, str | None]:
    origin_index = -1
    if origin_code:
        for index, line in enumerate(lines):
            match = _PAREN_CODE.search(line)
            if match and match.group(1) == origin_code:
                origin_index = index
                break

    for line in lines[origin_index + 1 :]:
        match = _PAREN_CODE.search(line)
        if not match or not re.fullmatch(r"[A-Z]{3}", match.group(1)):
            continue
        name, code = _split_place(line, TRAIN)
        if name and code and code != origin_code:
            return name, code
    return None, None


_ROUTE_ARROW = re.compile(r"^(?P<o>[^>]{2,60}?)\s*->\s*(?P<d>.{2,60})$")
_ROUTE_TO = re.compile(r"^(?P<o>[A-Z]{3})\s+(?:TO|-|–)\s+(?P<d>[A-Z]{3})$")
_STANDALONE_CODE = re.compile(r"^\(?([A-Z]{3})\)?$")


def _route_fallback(
    lines: list[str], transport: str
) -> tuple[tuple[str | None, str | None], tuple[str | None, str | None]] | None:
    """Origin and destination from lines such as ``BLR -> DEL``."""
    for line in lines:
        match = _ROUTE_ARROW.match(line)
        if match and not _starts_with_label(line):
            origin = _split_place(match.group("o"), transport)
            destination = _split_place(match.group("d"), transport)
            if (origin[0] or origin[1]) and (destination[0] or destination[1]):
                return origin, destination

    if transport in (FLIGHT, UNKNOWN):
        for line in lines:
            match = _ROUTE_TO.match(line)
            if (
                match
                and match.group("o") in AIRPORT_CITIES
                and match.group("d") in AIRPORT_CITIES
            ):
                return (None, match.group("o")), (None, match.group("d"))

        if transport == FLIGHT:
            codes: list[tuple[int, str]] = []
            for index, line in enumerate(lines):
                match = _STANDALONE_CODE.match(line)
                if (
                    match
                    and match.group(1) in AIRPORT_CITIES
                    and (not codes or codes[-1][1] != match.group(1))
                ):
                    codes.append((index, match.group(1)))
            if len(codes) >= 2:
                # Names are not guessed from neighbouring lines (they could be
                # headings); the caller fills the city from the airport table.
                return (None, codes[0][1]), (None, codes[1][1])
    return None


def _place_key(value: str) -> str:
    return re.sub(r"[^a-z0-9]", "", value.lower())


def _same_place(first: str | None, second: str | None) -> bool:
    if not first or not second:
        return False
    return _place_key(first) == _place_key(second)


# --------------------------------------------------------------------------
# Transport detection
# --------------------------------------------------------------------------

_SIGNALS: dict[str, tuple[tuple[str, int], ...]] = {
    FLIGHT: (
        (r"\bboarding pass\b", 4),
        (r"\bflights?\b", 2),
        (r"\bairlines?\b", 2),
        (r"\bairways\b", 2),
        (r"\bairports?\b", 2),
        (r"\bgate\b", 1),
        (r"\bterminal\b", 1),
        (r"\bweb check-?in\b", 1),
        (r"\bitinerary\b", 1),
    ),
    TRAIN: (
        (r"\bindian railways?\b", 4),
        (r"\birctc\b", 4),
        (r"\brailways?\b", 3),
        (r"\btrains?\b", 3),
        (r"\breservation slip\b", 3),
        (r"\bplatform\b", 2),
        (r"\bberth\b", 2),
        (r"\bquota\b", 2),
        (r"\bcoach\b", 1),
    ),
    BUS: (
        (r"\bbus\b", 3),
        (r"\b(?:redbus|abhibus|ksrtc|tsrtc|apsrtc|msrtc|gsrtc|upsrtc|rsrtc)\b", 4),
        (r"\b(?:boarding|dropping|pick-?up|drop) point\b", 3),
        (r"\btravels\b", 2),
        (r"\bvolvo\b", 1),
    ),
}


def _detect_transport(lines: list[str]) -> str:
    haystack = "\n".join(lines).lower()
    scores = {
        kind: sum(weight for pattern, weight in signals if re.search(pattern, haystack))
        for kind, signals in _SIGNALS.items()
    }
    if _airline_from_names(lines):
        scores[FLIGHT] += 3
    codes = {
        match.group(1)
        for line in lines
        if (match := _STANDALONE_CODE.match(line)) and match.group(1) in AIRPORT_CITIES
    }
    if len(codes) >= 2:
        scores[FLIGHT] += 2

    best = max(scores, key=lambda kind: scores[kind])
    ranked = sorted(scores.values(), reverse=True)
    if ranked[0] < 3 or ranked[0] == ranked[1]:
        return UNKNOWN
    return best


_AIRLINE_NAMES_BY_LENGTH = sorted(AIRLINE_CODES, key=len, reverse=True)


def _airline_from_names(lines: list[str]) -> str | None:
    haystack = "\n".join(lines)
    for name in _AIRLINE_NAMES_BY_LENGTH:
        spaced = r"\s+".join(re.escape(word) for word in name.split())
        if re.search(rf"(?<![A-Za-z]){spaced}(?![A-Za-z])", haystack, re.I):
            return name
    return None


# --------------------------------------------------------------------------
# Public entry point
# --------------------------------------------------------------------------

_BOOKING_STATUS = re.compile(
    r"\b(?:CNF|CONF|RAC|RLWL|GNWL|PQWL|RSWL|WL|CAN)\s*/\s*"
    r"(?P<coach>[A-Z]{1,2}\d{0,2})\s*/\s*(?P<berth>\d{1,3})"
    r"(?:\s*/\s*(?P<type>SIDE LOWER|SIDE UPPER|LOWER|MIDDLE|UPPER|WINDOW|AISLE))?",
)
_IRCTC_PASSENGER_ROW = re.compile(
    r"^\s*\d{1,2}[.)]?\s+(?P<name>[A-Za-z][A-Za-z .'-]{1,40})"
    r"(?:\s+\d{1,3}\s+(?:Male|Female|M|F|Other|Transgender|T))?"
    r"(?:\s+(?:CNF|CONF|RAC|RLWL|GNWL|PQWL|RSWL|WL|CAN)\s*/.*)?\s*$",
    re.IGNORECASE,
)

FIELDS: tuple[str, ...] = (
    "transport_type",
    "passenger",
    "operator",
    "service_number",
    "origin",
    "origin_code",
    "destination",
    "destination_code",
    "boarding_point",
    "dropping_point",
    "departure",
    "departure_date",
    "departure_time",
    "departure_text",
    "booking_reference",
    "seat",
    "train_name",
    "travel_class",
    "coach",
    "berth",
    "gate",
    "terminal",
    "boarding_time",
)


def parse_ticket(text: str) -> dict[str, Any]:
    """Extract trip details from ticket text.

    Every key in :data:`FIELDS` is always present; unknown values are ``None``.
    """
    result: dict[str, Any] = dict.fromkeys(FIELDS)
    result["transport_type"] = UNKNOWN
    if not isinstance(text, str) or not text.strip():
        return result

    lines = _split_packed(_expand_columns(_normalize(text[:MAX_TEXT_LENGTH])))
    if not lines:
        return result

    transport = _detect_transport(lines)
    result["transport_type"] = transport

    # --- passenger ------------------------------------------------------
    passenger = _find(lines, _labels("passenger", transport), _passenger)
    if passenger is None and transport == TRAIN:
        for line in lines:
            row = _IRCTC_PASSENGER_ROW.match(line)
            if row and (name := _passenger(row.group("name"))):
                passenger = name
                break
    result["passenger"] = passenger

    # --- operator / service number / train name -------------------------
    operator = _find(lines, _labels("operator", transport), _operator)
    service_number: str | None = None
    train_name = _find(lines, _labels("train_name", transport), _operator)

    if transport in (FLIGHT, UNKNOWN):
        service_number = _find(
            lines, _labels("flight_number", transport), _flight_number, loose=True
        )
        if service_number is None and transport == FLIGHT:
            for index, line in enumerate(lines):
                # Skip values that belong to a label (a gate such as "B12").
                if index and _starts_with_label(lines[index - 1]):
                    continue
                if re.fullmatch(r"[A-Za-z0-9]{2}\s?\d{3,4}", line):
                    service_number = _flight_number(line)
                    if service_number:
                        break
    if service_number is None and transport in (TRAIN, UNKNOWN):
        service_number = _find(lines, _labels("train_number", transport), _train_number)
        if service_number is None:
            combined = _find(
                lines,
                _labels("train_number_and_name", transport),
                lambda v: v if _train_number(v) else None,
            )
            if combined:
                service_number, name = _split_train(combined)
                train_name = train_name or name
    if service_number is None and transport in (BUS, UNKNOWN):
        service_number = _find(lines, _labels("bus_number", transport), _bus_number)

    if transport == FLIGHT and operator is None:
        operator = _airline_from_names(lines)
        if operator is None and service_number:
            operator = AIRLINE_BY_CODE.get(service_number.split()[0])
    if (
        transport == TRAIN
        and operator is None
        and re.search(r"\bindian railways?\b", "\n".join(lines), re.IGNORECASE)
    ):
        operator = "Indian Railways"

    result["operator"] = operator
    result["service_number"] = service_number
    result["train_name"] = train_name if transport in (TRAIN, UNKNOWN) else None

    # --- origin / destination ------------------------------------------
    origin_name, origin_code = _place_from_labels(
        lines, _labels("origin", transport), transport
    )
    boarding_name, boarding_code = _place_from_labels(
        lines, _labels("boarding_place", transport), transport
    )
    destination_name, destination_code = _place_from_labels(
        lines, _labels("destination", transport), transport
    )
    dropping_name, dropping_code = _place_from_labels(
        lines, _labels("dropping_place", transport), transport
    )

    # Printed route lines such as "Vellore -> Bengaluru" or "BLR -> DEL" come
    # before falling back to the boarding / dropping point as the trip's ends.
    if not (origin_name or origin_code) or not (destination_name or destination_code):
        route = _route_fallback(lines, transport)
        if route:
            if not (origin_name or origin_code):
                origin_name, origin_code = route[0]
            if not (destination_name or destination_code):
                destination_name, destination_code = route[1]

    if not (origin_name or origin_code) and (boarding_name or boarding_code):
        origin_name, origin_code = boarding_name, boarding_code
    if not (destination_name or destination_code) and (dropping_name or dropping_code):
        destination_name, destination_code = dropping_name, dropping_code
    if transport == TRAIN and not (destination_name or destination_code):
        destination_name, destination_code = _irctc_destination(lines, origin_code)

    if transport in (FLIGHT, UNKNOWN):
        if origin_code and not origin_name:
            origin_name = AIRPORT_CITIES.get(origin_code)
        if destination_code and not destination_name:
            destination_name = AIRPORT_CITIES.get(destination_code)

    # The same place cannot be both ends of a trip.
    if (origin_code and origin_code == destination_code) or _same_place(
        origin_name, destination_name
    ):
        destination_name, destination_code = None, None

    result["origin"], result["origin_code"] = origin_name, origin_code
    result["destination"], result["destination_code"] = (
        destination_name,
        destination_code,
    )

    # Boarding / dropping points are only kept when they add information.
    boarding_point = boarding_name
    if boarding_point is None and boarding_code and boarding_code != origin_code:
        boarding_point = boarding_code
    dropping_point = dropping_name
    if dropping_point is None and dropping_code and dropping_code != destination_code:
        dropping_point = dropping_code
    if _same_place(boarding_point, origin_name):
        boarding_point = None
    if _same_place(dropping_point, destination_name):
        dropping_point = None
    result["boarding_point"] = boarding_point
    result["dropping_point"] = dropping_point

    # --- date and time ---------------------------------------------------
    result.update(_resolve_departure(lines, transport))

    # --- booking reference ----------------------------------------------
    booking_validator = (
        _train_booking_reference if transport == TRAIN else _booking_reference
    )
    booking = _find(
        lines, _labels("booking_reference", transport), booking_validator, loose=True
    )
    if booking is None and transport == TRAIN:
        booking = _irctc_pnr(lines)
    if booking is None and transport in (BUS, UNKNOWN):
        booking = _find(lines, _labels("bus_reference", transport), _booking_reference)
    result["booking_reference"] = booking

    # --- seat, coach, berth, class, gate, terminal -----------------------
    result["seat"] = _find(lines, _labels("seat", transport), _seat, loose=True)
    result["travel_class"] = _find(
        lines, _labels("travel_class", transport), _travel_class
    )

    if transport in (TRAIN, UNKNOWN):
        coach = _find(lines, _labels("coach", transport), _coach)
        berth = _find(lines, _labels("berth", transport), _berth)
        for line in lines:
            status = _BOOKING_STATUS.search(line)
            if status:
                coach = coach or status.group("coach")
                if berth is None:
                    berth = status.group("berth")
                    seat_type = _clean(status.group("type") or "")
                    if seat_type:
                        berth = f"{berth} ({seat_type.title()})"
                break
        result["coach"], result["berth"] = coach, berth

    if transport in (FLIGHT, UNKNOWN):
        result["gate"] = _find(lines, _labels("gate", transport), _gate, loose=True)
        result["terminal"] = _find(
            lines, _labels("terminal", transport), _terminal, loose=True
        )
    if transport != FLIGHT:
        # On trains and buses the boarding time *is* the departure time.
        result["boarding_time"] = None

    return result
