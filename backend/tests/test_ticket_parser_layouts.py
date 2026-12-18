"""Layout, partial-extraction and false-positive tests for ``parse_ticket``."""

import random
import string

import pytest

from app.ticket_parser import FIELDS, parse_ticket


def non_null(result: dict) -> dict:
    return {key: value for key, value in result.items() if value is not None}


# --------------------------------------------------------------------------
# Air India boarding passes in several plausible text layouts
# --------------------------------------------------------------------------

AIR_INDIA_LABEL_ABOVE = """AIR INDIA
Boarding Pass
Passenger
MORGAN/ALEX MR
Flight
AI 503
From
Bengaluru
BLR
To
New Delhi
DEL
Date
22 Dec 2026
Departure
18:45
Boarding
18:05
Gate
B12
Seat
21C
PNR
H8JKLM
Class
Economy
"""

AIR_INDIA_SAME_LINE = """Air India
BOARDING PASS
Name: ALEX MORGAN
Flight: AI 503   Date: 22 DEC 2026
From: BENGALURU (BLR)
To: DELHI (DEL)
Departure: 18:45
Boarding Time: 18:05
Gate: 14
Terminal: 2
Seat: 21C
PNR: H8JKLM
"""

AIR_INDIA_TABLE = """AIR INDIA BOARDING PASS
Passenger  Flight  Date  Seat
MORGAN/ALEX MS  AI 503  22 Dec 2026  21C
From  To  Departure  PNR
BLR  DEL  18:45  H8JKLM
"""


@pytest.mark.parametrize(
    "text", [AIR_INDIA_LABEL_ABOVE, AIR_INDIA_SAME_LINE, AIR_INDIA_TABLE]
)
def test_air_india_layouts_extract_the_same_core_fields(text):
    result = parse_ticket(text)

    assert result["transport_type"] == "flight"
    assert result["operator"] == "Air India"
    assert result["passenger"] == "ALEX MORGAN"
    assert result["service_number"] == "AI 503"
    assert result["origin_code"] == "BLR"
    assert result["destination_code"] == "DEL"
    assert result["departure"] == "2026-12-22T18:45:00"
    assert result["departure_time"] == "18:45"
    assert result["booking_reference"] == "H8JKLM"
    assert result["seat"] == "21C"
    # Never the train-only fields.
    assert result["coach"] is None
    assert result["berth"] is None


def test_air_india_extras_are_captured_when_present():
    result = parse_ticket(AIR_INDIA_LABEL_ABOVE)

    assert result["gate"] == "B12"
    assert result["boarding_time"] == "18:05"
    assert result["travel_class"] == "Economy"
    assert result["origin"] == "Bengaluru"
    assert result["destination"] == "New Delhi"


def test_flight_boarding_time_is_never_used_as_departure_time():
    result = parse_ticket(
        """
        AIR INDIA BOARDING PASS
        Flight: AI 503
        From: Bengaluru (BLR)
        To: Delhi (DEL)
        Date: 22 Dec 2026
        Boarding Time: 18:05
        """
    )

    assert result["boarding_time"] == "18:05"
    assert result["departure_time"] is None
    assert result["departure"] == "2026-12-22T00:00:00"


def test_ocr_style_noise_is_tolerated():
    result = parse_ticket(
        """
        AIR  INDIA   E-TICKET
        Passenger Name : Alex  Morgan
        Flight Number : AI  503
        Departure Airport : Bengaluru ( BLR )
        Arrival Airport : New  Delhi ( DEL )
        Departure Date : 22  December  2026
        Departure Time : 18 : 45
        PNR : H8JKLM
        """
    )

    assert result["operator"] == "Air India"
    assert result["passenger"] == "Alex Morgan"
    assert result["service_number"] == "AI 503"
    assert result["origin_code"] == "BLR"
    assert result["destination"] == "New Delhi"
    assert result["departure"] == "2026-12-22T18:45:00"
    assert result["booking_reference"] == "H8JKLM"


def test_route_arrow_without_labels_and_unlabelled_date():
    result = parse_ticket(
        """
        IndiGo
        Booking confirmed
        6E 204
        Chennai → Mumbai
        Tue, 22 Dec 2026 09:30
        Booking reference: Q7T9KP
        """
    )

    assert result["transport_type"] == "flight"
    assert result["operator"] == "IndiGo"
    assert result["service_number"] == "6E 204"
    assert result["origin"] == "Chennai"
    assert result["destination"] == "Mumbai"
    assert result["departure"] == "2026-12-22T09:30:00"


def test_two_standalone_airport_codes_become_the_route():
    result = parse_ticket(
        """
        Air India
        Boarding Pass
        BLR
        DEL
        Date: 22 Dec 2026
        """
    )

    assert result["origin_code"] == "BLR"
    assert result["origin"] == "Bengaluru"
    assert result["destination_code"] == "DEL"


# --------------------------------------------------------------------------
# Partial / missing information
# --------------------------------------------------------------------------


def test_date_without_year_is_not_invented():
    result = parse_ticket(
        """
        Air India Boarding Pass
        Passenger: ALEX MORGAN
        Flight: AI 503
        From: BLR
        To: DEL
        Date: 22 Dec
        Departure: 18:45
        """
    )

    assert result["departure"] is None
    assert result["departure_date"] is None
    assert result["departure_time"] == "18:45"
    # The raw text is kept as a hint so the app can ask the user for the year.
    assert result["departure_text"] == "22 Dec 18:45"


def test_missing_fields_are_none_and_every_key_is_present():
    result = parse_ticket("AIR INDIA\nBoarding Pass\nFlight: AI 503")

    assert set(result) == set(FIELDS)
    assert result["service_number"] == "AI 503"
    assert result["origin"] is None
    assert result["destination"] is None
    assert result["departure"] is None
    assert result["passenger"] is None
    assert result["booking_reference"] is None
    assert result["seat"] is None


def test_label_without_a_value_does_not_borrow_the_next_label():
    result = parse_ticket(
        """
        FLIGHT BOOKING CONFIRMATION
        Passenger Name:
        Airline: Example Airways
        Seat:
        PNR:
        Flight Number: EX 204
        """
    )

    assert result["passenger"] is None
    assert result["seat"] is None
    assert result["booking_reference"] is None
    assert result["operator"] == "Example Airways"


def test_same_origin_and_destination_is_rejected():
    result = parse_ticket(
        "FLIGHT TICKET\nFrom: Chennai (MAA)\nTo: Chennai (MAA)\nFlight: EX 204"
    )

    assert result["origin_code"] == "MAA"
    assert result["destination"] is None
    assert result["destination_code"] is None


def test_empty_and_non_text_input():
    assert parse_ticket("")["transport_type"] == "unknown"
    assert non_null(parse_ticket("   \n\n  ")) == {"transport_type": "unknown"}
    assert set(parse_ticket("")) == set(FIELDS)


# --------------------------------------------------------------------------
# Trains
# --------------------------------------------------------------------------

IRCTC = """INDIAN RAILWAYS
E-TICKET / ELECTRONIC RESERVATION SLIP (ERS)
Booked From  CHENNAI CENTRAL (MAS)    To  KSR BENGALURU (SBC)
PNR: 4567891230   Train No./Name: 12658 / CHENNAI MAIL
Date of Journey: 22-Dec-2026   Class: 2A (AC 2 TIER)
Quota: GENERAL
Scheduled Departure*: 22:30 22-Dec-2026
Boarding At: MAS
Reservation Upto: SBC
Passenger Details
# Name Age Gender Booking Status Current Status
1. ALEX MORGAN 25 Male CNF/B2/35/LOWER CNF/B2/35/LOWER
Transaction ID: 100005678901
Date of Booking: 10-Dec-2026
"""


def test_irctc_style_ticket():
    result = parse_ticket(IRCTC)

    assert result["transport_type"] == "train"
    assert result["operator"] == "Indian Railways"
    assert result["service_number"] == "12658"
    assert result["train_name"] == "CHENNAI MAIL"
    assert result["origin"] == "CHENNAI CENTRAL"
    assert result["origin_code"] == "MAS"
    assert result["destination"] == "KSR BENGALURU"
    assert result["destination_code"] == "SBC"
    assert result["departure"] == "2026-12-22T22:30:00"
    assert result["booking_reference"] == "4567891230"
    assert result["passenger"] == "ALEX MORGAN"
    assert result["coach"] == "B2"
    assert result["berth"] == "35 (Lower)"
    assert result["travel_class"] == "2A (AC 2 TIER)"
    # The booking date must not be mistaken for the journey date.
    assert result["departure_date"] == "2026-12-22"
    # No flight-only fields on a train.
    assert result["gate"] is None
    assert result["terminal"] is None


def test_train_boarding_station_equal_to_origin_is_not_repeated():
    result = parse_ticket(
        """
        INDIAN RAILWAYS
        Train No: 12658
        From: MAS - CHENNAI CENTRAL
        Boarding Station: CHENNAI CENTRAL (MAS)
        To: SBC - KSR BENGALURU
        Date of Journey: 22 Dec 2026
        """
    )

    assert result["origin"] == "CHENNAI CENTRAL"
    assert result["boarding_point"] is None


def test_train_with_status_only_booking_info():
    result = parse_ticket(
        "INDIAN RAILWAYS\nTrain No: 12658\nPNR No.: 4567891230\nRAC/S4/12"
    )

    assert result["coach"] == "S4"
    assert result["berth"] == "12"
    assert result["booking_reference"] == "4567891230"


# --------------------------------------------------------------------------
# Buses
# --------------------------------------------------------------------------

REDBUS = """redBus
Your ticket
TIN: TXY12345678
PNR: A1B2C3D
Operator: KPN Travels
Bus Type: Volvo Multi-Axle A/C Sleeper
Vellore -> Bengaluru
Journey date: 22 Dec 2026
Boarding Point: Vellore New Bus Stand
Boarding time: 10:30 PM
Dropping Point: Kempegowda Bus Station
Dropping time: 04:30 AM, 23 Dec
Passenger: Alex Morgan
Seat No: U12
"""


def test_redbus_style_ticket_keeps_city_and_boarding_point_separate():
    result = parse_ticket(REDBUS)

    assert result["transport_type"] == "bus"
    assert result["operator"] == "KPN Travels"
    assert result["origin"] == "Vellore"
    assert result["destination"] == "Bengaluru"
    assert result["boarding_point"] == "Vellore New Bus Stand"
    assert result["dropping_point"] == "Kempegowda Bus Station"
    assert result["departure"] == "2026-12-22T22:30:00"
    assert result["seat"] == "U12"
    assert result["passenger"] == "Alex Morgan"
    assert result["booking_reference"] == "A1B2C3D"
    assert result["coach"] is None
    assert result["gate"] is None


def test_bus_ticket_number_used_when_no_pnr():
    result = parse_ticket(
        "BUS TICKET\nTicket No: T1234567\nFrom: Vellore\nTo: Bengaluru\n"
        "Journey Date: 22/12/2026"
    )

    assert result["booking_reference"] == "T1234567"


def test_flight_ticket_number_is_not_mistaken_for_pnr():
    result = parse_ticket(
        "FLIGHT E-TICKET\nTicket Number: 0987654321098\nFlight: EX 204"
    )

    assert result["booking_reference"] is None


# --------------------------------------------------------------------------
# Unrelated text must not produce values
# --------------------------------------------------------------------------


def test_recipe_text_produces_no_ticket_fields():
    result = parse_ticket(
        """
        Spicy Tomato Soup
        Ingredients: 4 tomatoes, 2 onions
        Serves 4
        Name: the cook
        Time: 30 minutes
        Seat of power: Delhi
        To taste: salt
        From scratch
        """
    )

    assert non_null(result) == {"transport_type": "unknown"}


def test_invoice_text_produces_no_trip_dates():
    result = parse_ticket(
        """
        INVOICE
        Date of Issue: 12 Dec 2026
        Invoice No: 100234
        Date: Due 31 Dec 2026
        Passenger Name: Details
        """
    )

    assert non_null(result) == {"transport_type": "unknown"}


def test_issue_and_booking_dates_are_not_used_as_departure():
    result = parse_ticket(
        """
        FLIGHT E-TICKET
        Airline: Example Airways
        Flight Number: EX 204
        Date of Issue: 01 Dec 2026
        Booked on: 02 Dec 2026
        """
    )

    assert result["departure"] is None


def test_gate_and_seat_tokens_are_not_read_as_flight_numbers():
    result = parse_ticket(
        """
        Boarding Pass
        Airline: Example Airways
        Gate
        B12
        Seat
        21C
        """
    )

    assert result["service_number"] is None
    assert result["gate"] == "B12"
    assert result["seat"] == "21C"


def test_a_stopword_after_a_label_is_not_a_name_or_reference():
    result = parse_ticket(
        "FLIGHT TICKET\nPassenger: Details\nPNR: Status\nFlight: EX 204"
    )

    assert result["passenger"] is None
    assert result["booking_reference"] is None


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        ("MORGAN/ALEX MR", "ALEX MORGAN"),
        ("MORGAN/ALEX JOHN MRS", "ALEX JOHN MORGAN"),
        ("Alex Morgan", "Alex Morgan"),
        ("O'Brien-Smith", "O'Brien-Smith"),
    ],
)
def test_passenger_name_forms(raw, expected):
    result = parse_ticket(f"FLIGHT TICKET\nPassenger Name: {raw}\nFlight: EX 204")

    assert result["passenger"] == expected


# --------------------------------------------------------------------------
# Dates
# --------------------------------------------------------------------------


@pytest.mark.parametrize(
    "value",
    [
        "22 Dec 2026",
        "22-Dec-2026",
        "22 December 2026",
        "22DEC2026",
        "22DEC26",
        "Dec 22, 2026",
        "Tue, 22 Dec 2026",
        "22/12/2026",
        "22-12-2026",
        "22.12.2026",
        "2026-12-22",
        "22nd December, 2026",
    ],
)
def test_date_formats(value):
    result = parse_ticket(f"FLIGHT TICKET\nFlight: EX 204\nDeparture Date: {value}")

    assert result["departure_date"] == "2026-12-22"


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("09:30", "09:30"),
        ("9:30 AM", "09:30"),
        ("6:45 PM", "18:45"),
        ("12:15 AM", "00:15"),
        ("12:15 PM", "12:15"),
        ("18:45 hrs", "18:45"),
        ("1845 hrs", "18:45"),
    ],
)
def test_time_formats(value, expected):
    result = parse_ticket(
        f"FLIGHT TICKET\nFlight: EX 204\nDeparture Date: 22 Dec 2026\n"
        f"Departure Time: {value}"
    )

    assert result["departure_time"] == expected


def test_impossible_dates_are_rejected():
    result = parse_ticket(
        "FLIGHT TICKET\nFlight: EX 204\nDeparture Date: 31/02/2026"
    )

    assert result["departure"] is None


# --------------------------------------------------------------------------
# Robustness
# --------------------------------------------------------------------------


def test_random_text_never_raises_and_keeps_every_key():
    rng = random.Random(1234)
    alphabet = string.ascii_letters + string.digits + " :-/(),.#*\n\t→"
    labels = ["From", "To", "PNR", "Seat", "Flight", "Date", "Name", "Train No"]

    for _ in range(300):
        pieces = []
        for _ in range(rng.randint(1, 30)):
            if rng.random() < 0.3:
                pieces.append(rng.choice(labels) + rng.choice([":", "", " -", "  "]))
            pieces.append(
                "".join(rng.choice(alphabet) for _ in range(rng.randint(0, 25)))
            )
        result = parse_ticket(rng.choice(["\n", " ", "  "]).join(pieces))

        assert set(result) == set(FIELDS)


def test_very_long_input_is_handled():
    text = "FLIGHT TICKET\n" + ("lorem ipsum dolor sit amet " * 20000)

    assert parse_ticket(text)["transport_type"] in {"flight", "unknown"}
