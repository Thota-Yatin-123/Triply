import 'package:material_ui/material_ui.dart';

/// How a trip is travelled. Drives the look of [TripCard].
enum TripTransport {
  flight,
  train,
  bus,

  /// Anything we don't have a dedicated ticket design for.
  other;

  /// Reads the `transport` text used by trip data ('Flight', 'Train', 'Bus').
  static TripTransport parse(Object? raw) {
    if (raw is! String) return TripTransport.other;
    return switch (raw.trim().toLowerCase()) {
      'flight' => TripTransport.flight,
      'train' => TripTransport.train,
      'bus' => TripTransport.bus,
      _ => TripTransport.other,
    };
  }
}

/// Everything a [TripCard] can show for one trip.
///
/// Only [transport], [origin], [destination] and [departure] are required.
/// Every other field is optional: if it is `null` (or blank) the card simply
/// leaves that detail out. Nothing is ever filled in with a made-up value.
@immutable
class TripCardData {
  const TripCardData({
    required this.transport,
    required this.origin,
    required this.destination,
    required this.departure,
    this.originCode,
    this.destinationCode,
    this.carrier,
    this.serviceNumber,
    this.coach,
    this.seat,
    this.isOngoing = false,
  });

  final TripTransport transport;

  /// City (flight), station (train) or boarding point (bus).
  final String origin;

  /// City (flight), station (train) or dropping point (bus).
  final String destination;

  final DateTime departure;

  /// Airport codes such as "MAA". Flights only.
  final String? originCode;
  final String? destinationCode;

  /// Airline (flight), train name (train) or operator (bus).
  final String? carrier;

  /// Flight number (flight) or train number (train).
  final String? serviceNumber;

  /// Coach, e.g. "B2". Shown for trains only.
  final String? coach;

  /// Seat or berth.
  final String? seat;

  final bool isOngoing;

  /// Builds card data from the trip maps used on the Home and My Trips
  /// screens.
  ///
  /// Required keys: `from`, `to`, `departure` (a [DateTime]) and `transport`.
  /// Optional keys (all plain text, all safe to leave out):
  /// `from_code`, `to_code`, `carrier`, `service_number`, `coach`, `seat`.
  /// A `status` of `'ongoing'` marks the trip as in progress.
  factory TripCardData.fromMap(Map<String, dynamic> map) {
    return TripCardData(
      transport: TripTransport.parse(map['transport']),
      origin: _text(map['from']) ?? '',
      destination: _text(map['to']) ?? '',
      departure: map['departure'] as DateTime,
      originCode: _text(map['from_code']),
      destinationCode: _text(map['to_code']),
      carrier: _text(map['carrier']),
      serviceNumber: _text(map['service_number']),
      coach: _text(map['coach']),
      seat: _text(map['seat']),
      isOngoing: map['status'] == 'ongoing',
    );
  }

  /// "IndiGo · 6E 204", just "IndiGo", just "6E 204", or `null`.
  String? get serviceLine {
    final parts = [carrier, serviceNumber].whereType<String>().toList();
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// Trimmed text, or `null` when the value is missing, not text, or blank.
String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
