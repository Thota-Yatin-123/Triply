/// Counts derived from the user's real, already-loaded trips.
class TravelStats {
  const TravelStats({
    required this.total,
    required this.flights,
    required this.trains,
    required this.buses,
  });

  final int total;
  final int flights;
  final int trains;
  final int buses;

  bool get isEmpty => total == 0;

  static const _flightValues = {
    'flight',
    'flights',
    'air',
    'plane',
    'airplane',
    'aeroplane',
  };
  static const _trainValues = {'train', 'trains', 'rail', 'railway'};
  static const _busValues = {'bus', 'buses', 'coach'};

  /// `trip['transport']` is whatever the app saved. Anything that is not a
  /// flight, train or bus still counts towards [total].
  factory TravelStats.fromTrips(Iterable<Map<String, dynamic>> trips) {
    var total = 0;
    var flights = 0;
    var trains = 0;
    var buses = 0;

    for (final trip in trips) {
      total++;
      final transport = (trip['transport'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (_flightValues.contains(transport)) {
        flights++;
      } else if (_trainValues.contains(transport)) {
        trains++;
      } else if (_busValues.contains(transport)) {
        buses++;
      }
    }

    return TravelStats(
      total: total,
      flights: flights,
      trains: trains,
      buses: buses,
    );
  }
}
