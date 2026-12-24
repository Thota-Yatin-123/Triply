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
