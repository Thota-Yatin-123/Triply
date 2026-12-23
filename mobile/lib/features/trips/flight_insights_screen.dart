import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/triply_config.dart';
import '../../core/theme/triply_tokens.dart';

class FlightInsightsScreen extends StatefulWidget {
  const FlightInsightsScreen({
    required this.flightNumber,
    required this.departureDate,
    super.key,
  });

  final String flightNumber;
  final DateTime departureDate;

  @override
  State<FlightInsightsScreen> createState() => _FlightInsightsScreenState();
}

class _FlightInsightsScreenState extends State<FlightInsightsScreen> {
  Map<String, dynamic>? _flight;
  String? _error;
  bool _loading = true;

  String get _carrier {
    final match = RegExp(
      r'^([A-Z0-9]{2,3})\s*',
      caseSensitive: false,
    ).firstMatch(widget.flightNumber.trim());

    return match?.group(1)?.toUpperCase() ?? '';
  }

  String get _number {
    final match = RegExp(
      r'^[A-Z0-9]{2,3}\s*(\d{1,5}[A-Z]?)$',
      caseSensitive: false,
    ).firstMatch(widget.flightNumber.trim());

    return match?.group(1)?.toUpperCase() ?? '';
  }

  @override
  void initState() {
    super.initState();
    _loadFlight();
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return {};
  }

  String _str(dynamic value) => value == null ? '' : value.toString().trim();

  Future<void> _loadFlight() async {
    if (_carrier.isEmpty || _number.isEmpty) {
      setState(() {
        _loading = false;
        _error =
            'A valid airline code and flight number are required. '
            'Expected format: AI 2523.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final session = Supabase.instance.client.auth.currentSession;

      if (session == null) {
        throw Exception('Please sign in again to track this flight.');
      }

      final base = TriplyConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final date = widget.departureDate;

      final departureDate =
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';

      final uri = Uri.parse(
        '$base/flights/${Uri.encodeComponent(_carrier)}/'
        '${Uri.encodeComponent(_number)}',
      ).replace(queryParameters: {'departure_date': departureDate});

      final response = await http
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer ${session.accessToken}',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 25));

      final decoded = jsonDecode(response.body);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map
            ? (decoded['detail'] ?? decoded['message'])?.toString()
            : null;

        throw Exception(message ?? 'Flight information is unavailable.');
      }

      if (decoded is! Map || decoded['flight'] is! Map) {
        throw Exception('Unexpected response from flight service.');
      }

      if (!mounted) return;

      setState(() {
        _flight = Map<String, dynamic>.from(decoded['flight'] as Map);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _time(dynamic value) {
    if (value is Map) {
      final times = Map<String, dynamic>.from(value);
      value = times['local'] ?? times['utc'];
    }

    final raw = _str(value).trim();
    if (raw.isEmpty) return '';

    // Airport schedule times may arrive as plain HH:mm strings.
    final clock = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(raw);

    if (clock != null) {
      final hour24 = int.parse(clock.group(1)!);
      final minute = int.parse(clock.group(2)!);

      if (hour24 > 23 || minute > 59) return raw;

      final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
      final period = hour24 < 12 ? 'AM' : 'PM';

      return '$hour12:${minute.toString().padLeft(2, '0')} $period';
    }

    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;

    final local = parsed.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;

    return '$hour:${local.minute.toString().padLeft(2, '0')} '
        '${local.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _variation(dynamic value) {
    final raw = _str(value);
    if (raw.isEmpty) return '';

    final duration = raw.split(':');
    if (duration.length != 3) return '';

    final hours = int.tryParse(duration[0]) ?? 0;
    final minutes = int.tryParse(duration[1]) ?? 0;
    final seconds = int.tryParse(duration[2]) ?? 0;

    final total = hours * 60 + minutes + (seconds >= 30 ? 1 : 0);
    if (total == 0) return 'On time';

    final late = !raw.startsWith('-');
    return '$total min ${late ? 'late' : 'early'}';
  }

  Widget _card({
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TriplyType.title.copyWith(color: TriplyColors.ink),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _info(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TriplyType.bodySm.copyWith(
                color: TriplyColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _airportPanel({
    required String title,
    required Map<String, dynamic> airport,
    required Map<String, dynamic> schedule,
    required Map<String, dynamic> estimated,
    required Map<String, dynamic> actual,
    required String? terminal,
    required String? gate,
    required String? baggage,
    required String timeKey,
    required String variationKey,
  }) {
    final scheduledTime = _str(_map(schedule['time'])['local']);
    final estimatedTime = estimated[timeKey];
    final actualTime = actual[timeKey];

    return _card(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _str(airport['code']).isEmpty
                ? 'Airport unavailable'
                : _str(airport['code']),
            style: TriplyType.headline.copyWith(color: TriplyColors.skyDeep),
          ),
          const SizedBox(height: 17),
          _info('Scheduled', _time(scheduledTime)),
          _info('Estimated', estimatedTime == null ? '' : _time(estimatedTime)),
          _info('Actual', actualTime == null ? '' : _time(actualTime)),
          _info('Terminal', terminal ?? ''),
          _info('Gate', gate ?? ''),
          _info('Baggage belt', baggage ?? ''),
          _info('Timing', _variation(estimated[variationKey])),
        ],
      ),
    );
  }

  Widget _content() {
    final route = _map(_flight?['route']);
    final departure = _map(route['departure']);
    final arrival = _map(route['arrival']);
    final status = _map(_flight?['status']);

    final departureStatus = _map(status['departure']);
    final arrivalStatus = _map(status['arrival']);

    final depEstimated = _map(departureStatus['estimated']);
    final depActual = _map(departureStatus['actual']);
    final arrEstimated = _map(arrivalStatus['estimated']);
    final arrActual = _map(arrivalStatus['actual']);

    final state = _str(status['state']);
    final aircraft = _map(status['aircraft']);
    final aircraftType = _map(aircraft['actualAircraftType']);
    final diversion = _map(status['diversionAirport']);

    final stateLabel = state.isEmpty
        ? 'Status unavailable'
        : state.replaceAllMapped(
            RegExp(r'([a-z])([A-Z])'),
            (match) => '${match.group(1)} ${match.group(2)}',
          );

    final updated = _str(status['updatedAt']);
    final updatedDate = DateTime.tryParse(updated);

    return Column(
      children: [
        _card(
          title: 'Flight Status',
          trailing: IconButton(
            onPressed: _loading ? null : _loadFlight,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh flight status',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: TriplyColors.skyTint,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  stateLabel,
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.skyDeep,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _str(departure['code']),
                          style: TriplyType.headline.copyWith(
                            color: TriplyColors.ink,
                          ),
                        ),
                        Text(
                          _str(departure['time']) == ''
                              ? ''
                              : _time(_map(departure['time'])['local']),
                          style: TriplyType.caption,
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.flight_rounded,
                    color: TriplyColors.skyDeep,
                    size: 25,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _str(arrival['code']),
                          style: TriplyType.headline.copyWith(
                            color: TriplyColors.ink,
                          ),
                        ),
                        Text(
                          _time(_map(arrival['time'])['local']),
                          style: TriplyType.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (updatedDate != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Last updated ${_time(updatedDate.toIso8601String())}',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
              ],
              if (diversion.isNotEmpty)
                _info('Diversion airport', _str(diversion['iata'])),
            ],
          ),
        ),
        _airportPanel(
          title: 'Departure',
          airport: departure,
          schedule: departure,
          estimated: depEstimated,
          actual: depActual,
          terminal: _str(departureStatus['terminal']),
          gate: _str(departureStatus['gate']),
          baggage: null,
          timeKey: 'outGate',
          variationKey: 'outGateVariation',
        ),
        _airportPanel(
          title: 'Arrival',
          airport: arrival,
          schedule: arrival,
          estimated: arrEstimated,
          actual: arrActual,
          terminal: _str(arrivalStatus['terminal']),
          gate: null,
          baggage: _str(arrivalStatus['baggage']),
          timeKey: 'inGate',
          variationKey: 'inGateVariation',
        ),
        _card(
          title: 'Aircraft',
          child: Column(
            children: [
              _info('Aircraft type', _str(aircraftType['iata'])),
              _info(
                'Registration',
                _str(aircraft['aircraftRegistrationNumber']),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _flight == null) {
      return _card(
        title: 'Flight Insights',
        child: const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_error != null && _flight == null) {
      return _card(
        title: 'Flight Insights',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _error!,
              style: TriplyType.bodySm.copyWith(color: TriplyColors.inkMuted),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _loadFlight,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Refresh failed: $_error',
              style: TriplyType.caption.copyWith(
                color: TriplyColors.fieldError,
              ),
            ),
          ),
        _content(),
      ],
    );
  }
}
