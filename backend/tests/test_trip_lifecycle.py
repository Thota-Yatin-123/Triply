from datetime import UTC, datetime

from app.trip_lifecycle import _actual_arrival


def test_nested_oag_actual_arrival_prefers_in_gate():
    result = _actual_arrival({
        "arrival": {
            "actualTime": {
                "onGround": {
                    "utc": "2026-12-19T11:50:00+00:00",
                },
                "inGate": {
                    "utc": "2026-12-19T11:58:00+00:00",
                },
            }
        }
    })

    assert result == datetime(2026, 12, 19, 11, 58, tzinfo=UTC)


def test_nested_oag_actual_arrival_falls_back_to_on_ground():
    result = _actual_arrival({
        "arrival": {
            "actualTime": {
                "onGround": {
                    "utc": "2026-12-19T11:50:00+00:00",
                }
            }
        }
    })

    assert result == datetime(2026, 12, 19, 11, 50, tzinfo=UTC)


def test_flat_oag_actual_arrival_still_works():
    result = _actual_arrival({
        "arrival": {
            "actualTime": {
                "utc": "2026-12-19T11:58:00+00:00",
            }
        }
    })

    assert result == datetime(2026, 12, 19, 11, 58, tzinfo=UTC)


def test_same_flight_accepts_oag_separate_utc_date_and_time():
    from app.trip_lifecycle import _same_flight

    trip = {
        "service_number": "6E 6158",
        "carrier": "6E",
        "from_code": "MAA",
        "to_code": "HYD",
    }

    flight = {
        "flightNumber": "6158",
        "carrier": {"iata": "6E"},
        "departure": {
            "airport": {"iata": "MAA"},
            "date": {"utc": "2026-12-19", "local": "2026-12-19"},
            "time": {"utc": "10:15", "local": "15:45"},
        },
        "arrival": {"airport": {"iata": "HYD"}},
    }

    departure = datetime(2026, 12, 19, 10, 15, tzinfo=UTC)

    assert _same_flight(flight, trip, departure, "6E", "6158")


def test_same_flight_rejects_different_departure_time():
    from app.trip_lifecycle import _same_flight

    trip = {
        "service_number": "6E 6158",
        "carrier": "6E",
        "from_code": "MAA",
        "to_code": "HYD",
    }

    flight = {
        "flightNumber": "6158",
        "carrier": {"iata": "6E"},
        "departure": {
            "airport": {"iata": "MAA"},
            "date": {"utc": "2026-12-20"},
            "time": {"utc": "15:15"},
        },
        "arrival": {"airport": {"iata": "HYD"}},
    }

    departure = datetime(2026, 12, 19, 10, 15, tzinfo=UTC)

    assert not _same_flight(flight, trip, departure, "6E", "6158")
