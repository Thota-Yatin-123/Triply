from app.ticket_parser import parse_ticket


def test_flight_ticket():
    result = parse_ticket("""
    FLIGHT BOOKING CONFIRMATION
    Passenger Name: Alex Morgan
    Airline: Example Airways
    Flight Number: EX 204
    From: Chennai (MAA)
    To: New Delhi (DEL)
    Departure Date: 22 Dec 2026
    Departure Time: 09:30
    PNR: ABC123
    Seat Number: 14A
    """)

    assert result["transport_type"] == "flight"
    assert result["service_number"] == "EX 204"
    assert result["origin_code"] == "MAA"
    assert result["destination_code"] == "DEL"
    assert result["departure"] == "2026-12-22T09:30:00"
    assert result["booking_reference"] == "ABC123"


def test_train_ticket():
    result = parse_ticket("""
    INDIAN RAILWAYS
    Passenger: Alex Morgan
    Train No: 12658
    Boarding Station: Chennai Central (MAS)
    Destination Station: Bengaluru (SBC)
    Date of Journey: 22 December 2026
    Seat No: S4-32
    PNR Number: 1234567890
    """)

    assert result["transport_type"] == "train"
    assert result["service_number"] == "12658"
    assert result["origin_code"] == "MAS"
    assert result["destination_code"] == "SBC"
    assert result["departure"] == "2026-12-22T00:00:00"
    assert result["booking_reference"] == "1234567890"


def test_bus_ticket():
    result = parse_ticket("""
    BUS TICKET
    Traveller: Alex Morgan
    Bus Operator: Example Travels
    Service No: BT204
    From: Vellore
    To: Bengaluru
    Journey Date: 22/12/2026
    Boarding Time: 10:30 PM
    Booking ID: BUS12345
    Seat: U12
    """)

    assert result["transport_type"] == "bus"
    assert result["service_number"] == "BT204"
    assert result["departure"] == "2026-12-22T22:30:00"
    assert result["booking_reference"] == "BUS12345"
    assert result["seat"] == "U12"


def test_realistic_irctc_ticket():
    result = parse_ticket("""
    INDIAN RAILWAYS
    ELECTRONIC RESERVATION SLIP

    PNR: 4567891230
    Train Number: 12658
    Train Name: CHENNAI MAIL
    Class: 2A
    Date of Journey: 22 Dec 2026

    From: MAS - CHENNAI CENTRAL
    To: SBC - KSR BENGALURU
    Departure Time: 22:30

    Passenger Name: Alex Morgan
    Coach: B2
    Berth: 35
    """)

    assert result["transport_type"] == "train"
    assert result["booking_reference"] == "4567891230"
    assert result["service_number"] == "12658"
    assert result["train_name"] == "CHENNAI MAIL"
    assert result["travel_class"] == "2A"
    assert result["departure"] == "2026-12-22T22:30:00"
    assert result["coach"] == "B2"
    assert result["berth"] == "35"


def test_indigo_confirmation():
    result = parse_ticket("""
    INDIGO
    BOOKING CONFIRMATION

    Booking Reference: Q7T9KP
    Passenger Name: Alex Morgan
    Airline: IndiGo
    Flight: 6E 204
    From: Chennai (MAA)
    To: Mumbai (BOM)
    Departure Date: 22 Dec 2026
    Departure Time: 09:30
    Seat Number: 12A
    """)

    assert result["transport_type"] == "flight"
    assert result["operator"] == "IndiGo"
    assert result["service_number"] == "6E 204"
    assert result["origin_code"] == "MAA"
    assert result["destination_code"] == "BOM"
    assert result["departure"] == "2026-12-22T09:30:00"
    assert result["booking_reference"] == "Q7T9KP"
    assert result["seat"] == "12A"


def test_air_india_confirmation():
    result = parse_ticket("""
    AIR INDIA
    E-TICKET ITINERARY

    PNR: H8JKLM
    Passenger Name: Alex Morgan
    Airline: Air India
    Flight Number: AI 503
    Departure Airport: Bengaluru (BLR)
    Arrival Airport: New Delhi (DEL)
    Departure Date: 22 December 2026
    Departure Time: 18:45
    Seat Number: 21C
    """)

    assert result["transport_type"] == "flight"
    assert result["operator"] == "Air India"
    assert result["service_number"] == "AI 503"
    assert result["origin_code"] == "BLR"
    assert result["destination_code"] == "DEL"
    assert result["departure"] == "2026-12-22T18:45:00"
    assert result["booking_reference"] == "H8JKLM"
    assert result["seat"] == "21C"


def test_redbus_confirmation():
    result = parse_ticket("""
    redBus
    BUS TICKET / BOOKING CONFIRMATION

    Booking ID: 987654321
    Passenger Name: Alex Morgan
    Bus Operator: KPN Travels
    Bus Number: KPN 204

    From: Vellore
    Boarding Point: Vellore New Bus Stand
    To: Bengaluru
    Dropping Point: Kempegowda Bus Station

    Date of Journey: 22 Dec 2026
    Boarding Time: 10:30 PM
    Seat Number: U12
    """)

    assert result["transport_type"] == "bus"
    assert result["operator"] == "KPN Travels"
    assert result["booking_reference"] == "987654321"
    assert result["origin"] == "Vellore"
    assert result["destination"] == "Bengaluru"
    assert result["boarding_point"] == "Vellore New Bus Stand"
    assert result["dropping_point"] == "Kempegowda Bus Station"
    assert result["departure"] == "2026-12-22T22:30:00"
    assert result["seat"] == "U12"


def test_bus_ticket_with_coach_details():
    result = parse_ticket("""
    BUS BOOKING CONFIRMATION
    Operator: KPN Travels
    Bus Number: KPN 204
    Coach Type: Sleeper AC
    From: Vellore
    To: Bengaluru
    Journey Date: 22 Dec 2026
    """)

    assert result["transport_type"] == "bus"


def test_flight_iso_date_with_ampm_time():
    result = parse_ticket("""
    FLIGHT BOOKING CONFIRMATION
    Airline: Example Airways
    Flight Number: EX 204
    From: Chennai (MAA)
    To: Mumbai (BOM)
    Departure Date: 2026-12-22
    Departure Time: 09:30 AM
    """)

    assert result["departure"] == "2026-12-22T09:30:00"


def test_passenger_and_booking_reference_variations():
    result = parse_ticket("""
    FLIGHT E-TICKET
    Passenger Name - Alex Morgan Smith
    Airline: Example Airways
    Flight Number: EX 204
    Booking Reference : ab12cd
    From: Chennai (MAA)
    To: Mumbai (BOM)
    Departure Date: 22 Dec 2026
    Departure Time: 09:30
    """)

    assert result["passenger"] == "Alex Morgan Smith"
    assert result["booking_reference"] == "AB12CD"


def test_irctc_ticket_with_split_station_and_passenger_rows():
    result = parse_ticket("""
    MY TICKET
    Electronic Reservation Slip (ERS) Normal User
    Booked from
    KATPADI JN. (KPD)
    Start Date* 19-Dec-2026
    PNR
    KATPADI JN. (KPD)
    Departure* 08:55 19-Dec-2026
    Train No./Name
    4955363335
    12028/SHATABDI EXP
    Quota
    GENERAL (GN)
    Passenger Details
    # Name
    1. SAMPLE PASSENGER
    Distance
    130 KM
    MGR CHENNAI CTL (MAS)
    Arrival* 11:00 19-Dec-2026
    Class
    EXECUTIVE CLASS
    (EC)
    """)

    assert result["transport_type"] == "train"
    assert result["origin_code"] == "KPD"
    assert result["destination"] == "MGR CHENNAI CTL"
    assert result["destination_code"] == "MAS"
    assert result["passenger"] == "SAMPLE PASSENGER"
    assert result["booking_reference"] == "4955363335"
    assert result["service_number"] == "12028"
    assert result["train_name"] == "SHATABDI EXP"
    assert result["booking_reference"] == "4955363335"
    assert result["service_number"] == "12028"
    assert result["train_name"] == "SHATABDI EXP"
