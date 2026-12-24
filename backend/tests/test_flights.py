from app.flights import _normalise


def _flight(status_details):
    return {
        "carrier": {"iata": "AI", "icao": "AIC"},
        "flightNumber": "101",
        "departure": {},
        "arrival": {},
        "statusDetails": status_details,
    }


def test_actual_arrival_survives_newer_status_without_actual_time():
    actual = {"utc": "2026-12-19T12:30:00Z"}

    flight = _normalise(
        _flight(
            [
                {
                    "updatedAt": "2026-12-19T12:35:00Z",
                    "arrival": {"actualTime": actual},
                },
                {
                    "updatedAt": "2026-12-19T13:00:00Z",
                    "state": "Landed",
                    "arrival": {"estimatedTime": {"utc": "2026-12-19T12:25:00Z"}},
                },
            ]
        )
    )

    assert flight["status"]["state"] == "Landed"
    assert flight["status"]["arrival"]["actual"] == actual


def test_newest_actual_arrival_is_selected():
    earlier = {"utc": "2026-12-19T12:20:00Z"}
    later = {"utc": "2026-12-19T12:30:00Z"}

    flight = _normalise(
        _flight(
            [
                {
                    "updatedAt": "2026-12-19T12:25:00Z",
                    "arrival": {"actualTime": earlier},
                },
                {
                    "updatedAt": "2026-12-19T12:35:00Z",
                    "arrival": {"actualTime": later},
                },
            ]
        )
    )

    assert flight["status"]["arrival"]["actual"] == later


def test_actual_departure_is_preserved_across_status_updates():
    actual = {"utc": "2026-12-19T08:00:00Z"}

    flight = _normalise(
        _flight(
            [
                {
                    "updatedAt": "2026-12-19T08:05:00Z",
                    "departure": {"actualTime": actual},
                },
                {
                    "updatedAt": "2026-12-19T09:00:00Z",
                    "state": "En Route",
                    "departure": {"estimatedTime": {"utc": "2026-12-19T08:10:00Z"}},
                },
            ]
        )
    )

    assert flight["status"]["departure"]["actual"] == actual
