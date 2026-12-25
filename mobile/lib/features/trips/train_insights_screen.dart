import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/triply_config.dart';
import '../../core/theme/triply_tokens.dart';
import 'train/train_booking_card.dart';
import 'train/train_boarding_card.dart';
import 'train/train_arrival_card.dart';
import 'train/train_formation.dart';
import 'train/train_formation_card.dart';
import 'train/train_formatters.dart';
import 'train/train_identity_strip.dart';
import 'train/train_journey_data.dart';
import 'train/train_live_card.dart';
import 'train/train_stops_card.dart';

class TrainInsightsScreen extends StatefulWidget {
  const TrainInsightsScreen({
    required this.trainNumber,
    required this.journeyDate,
    required this.stationCode,
    required this.coach,
    this.tripId = '',
    this.pnr = '',
    this.originName = '',
    this.originCode = '',
    this.destinationName = '',
    this.destinationCode = '',
    this.carrierName = '',
    this.passenger = '',
    this.seat = '',
    this.reservationStatus = '',
    super.key,
  });

  final String trainNumber;
  final String journeyDate;
  final String stationCode;
  final String coach;
  final String tripId;
  final String pnr;

  /// The passenger's own journey, used to tell it apart from the train's
  /// full route and to mark their stops. All optional.
  final String originName;
  final String originCode;
  final String destinationName;
  final String destinationCode;

  /// Name saved on the ticket, used only if the train services have none.
  final String carrierName;

  final String passenger;
  final String seat;
  final String reservationStatus;

  @override
  State<TrainInsightsScreen> createState() => _TrainInsightsScreenState();
}

class _TrainInsightsScreenState extends State<TrainInsightsScreen> {
  static const _baseUrl = 'https://lokox.devh.in';

  Map<String, dynamic>? _live;
  Map<String, dynamic>? _schedule;
  Map<String, dynamic>? _pnrData;
  Map<String, dynamic>? _coachData;

  String? _liveError;
  String? _scheduleError;
  String? _pnrError;
  String? _coachError;

  bool _loadingLive = true;
  bool _loadingSchedule = true;
  bool _loadingPnr = false;
  bool _loadingCoaches = true;
  Timer? _arrivalCheckTimer;
  bool _arrivalRecorded = false;
  bool _recordingArrival = false;

  @override
  void initState() {
    super.initState();
    _loadLive();
    _loadSchedule();
    _loadCoaches();
    _arrivalCheckTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (mounted && !_loadingLive && !_arrivalRecorded) {
        _loadLive();
      }
    });
  }

  @override
  void dispose() {
    _arrivalCheckTimer?.cancel();
    super.dispose();
  }

  /// Turns any failure into a sentence a passenger can act on. Messages the
  /// services send are kept only when they read like plain language;
  /// anything technical is replaced by [fallback].
  String _friendly(Object error, {required String fallback}) {
    if (error is TimeoutException) {
      return 'This is taking longer than usual. Please try again.';
    }
    if (error is http.ClientException) {
      return 'You seem to be offline. Check your connection and try again.';
    }
    if (error is FormatException) return fallback;

    final message = error.toString().replaceFirst('Exception: ', '').trim();
    final technical =
        message.isEmpty ||
        RegExp(
          r'\(\d{3}\)|Instance of|Exception|Error|Loko|status code|type ',
          caseSensitive: false,
        ).hasMatch(message);
    return technical ? fallback : message;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await http
        .post(
          Uri.parse('$_baseUrl$path'),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'Origin': 'https://loko.devh.in',
            'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 25));

    final decoded = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map
          ? (decoded['error'] ?? decoded['message'] ?? decoded['detail'])
                ?.toString()
          : null;
      throw Exception(
        message ?? 'Loko request failed (${response.statusCode}).',
      );
    }

    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is List) return {'results': decoded};

    throw Exception('Unexpected response from Loko.');
  }

  Map<String, dynamic> _payload(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return response;
  }

  Future<void> _loadLive() async {
    setState(() {
      _loadingLive = true;
      _liveError = null;
    });

    try {
      final result = await _post('/api/v1/train/live/status', {
        'train_number': widget.trainNumber,
        'date': widget.journeyDate,
      });

      if (!mounted) return;
      setState(() {
        _live = _payload(result);
        _loadingLive = false;
      });
      await _recordArrivalIfReached();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _liveError = _friendly(
          error,
          fallback: 'We could not get this train’s live position right now.',
        );
        _loadingLive = false;
      });
    }
  }

  Future<void> _recordArrivalIfReached() async {
    if (widget.tripId.isEmpty ||
        widget.destinationCode.trim().isEmpty ||
        _arrivalRecorded ||
        _recordingArrival ||
        _live == null ||
        _schedule == null) {
      return;
    }

    final journey = TrainJourneyData(
      live: _live,
      schedule: _schedule,
      boardingCode: widget.originCode,
      destinationCode: widget.destinationCode,
    );

    // The train must be at or beyond the passenger's destination in the
    // ordered route. Expected timetable values are never used as actuals.
    if (journey.destinationIndex < 0 ||
        journey.currentIndex < journey.destinationIndex) {
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    _recordingArrival = true;
    try {
      final observedAt = DateTime.now().toUtc().toIso8601String();
      final updated = await Supabase.instance.client
          .from('trips')
          .update({'actual_arrival_at': observedAt, 'status': 'completed'})
          .eq('id', widget.tripId)
          .eq('user_id', user.id)
          .isFilter('actual_arrival_at', null)
          .inFilter('status', ['upcoming', 'ongoing'])
          .select('id')
          .maybeSingle();

      if (!mounted) return;

      if (updated != null) {
        _arrivalRecorded = true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Destination reached. Journey moved to Travel History.',
            ),
          ),
        );
      } else {
        // No matching active row usually means another update already
        // recorded/completed this trip.
        _arrivalRecorded = true;
      }
    } catch (error) {
      debugPrint('[TRAIN ARRIVAL] Could not save detected arrival: $error');
    } finally {
      _recordingArrival = false;
    }
  }

  Future<void> _loadSchedule() async {
    setState(() {
      _loadingSchedule = true;
      _scheduleError = null;
    });

    try {
      final result = await _post('/api/v1/train/schedule', {
        'train': widget.trainNumber,
        if (widget.stationCode.trim().isNotEmpty)
          'src_st': widget.stationCode.trim().toUpperCase(),
        if (widget.destinationCode.trim().isNotEmpty)
          'dst_st': widget.destinationCode.trim().toUpperCase(),
      });

      final schedulePayload = _payload(result);
      final scheduleStations = schedulePayload['stations'];

      debugPrint('========== TRIPLY SCHEDULE DEBUG ==========');
      debugPrint('[SCHEDULE] Top-level keys: ${schedulePayload.keys.toList()}');
      debugPrint('[SCHEDULE] Destination requested: ${widget.destinationCode}');
      debugPrint('[SCHEDULE] Stations type: ${scheduleStations.runtimeType}');
      if (scheduleStations is List) {
        debugPrint('[SCHEDULE] Station count: ${scheduleStations.length}');
        for (final item in scheduleStations) {
          if (item is Map) {
            debugPrint(
              '[SCHEDULE] ${item['code'] ?? item['station_code']}: '
              'name=${item['name']}, arrival=${item['arr_time']}, '
              'departure=${item['dep_time']}',
            );
          }
        }
      }
      debugPrint('==========================================');

      if (!mounted) return;
      setState(() {
        _schedule = schedulePayload;
        _loadingSchedule = false;
      });
      await _recordArrivalIfReached();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _scheduleError = _friendly(
          error,
          fallback: 'The train schedule is not available right now.',
        );
        _loadingSchedule = false;
      });
    }
  }

  Future<void> _loadCoaches() async {
    final station = widget.stationCode.trim().toUpperCase();
    final train = widget.trainNumber.trim();

    if (station.isEmpty || train.isEmpty) {
      setState(() {
        _loadingCoaches = false;
        _coachError = 'A train number and boarding station are needed to find coach positions.';
      });
      return;
    }

    setState(() {
      _loadingCoaches = true;
      _coachError = null;
    });

    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        throw Exception('Please sign in again to load coach positions.');
      }

      final base = TriplyConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.parse(
        '$base/trains/${Uri.encodeComponent(train)}/coaches/${Uri.encodeComponent(station)}',
      );

      final response = await http
          .get(
            uri,
            headers: {
              'Authorization': 'Bearer ${session.accessToken}',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));

      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = decoded is Map
            ? (decoded['detail'] ?? decoded['message'])?.toString()
            : null;
        throw Exception(message ?? 'Coach positions are unavailable.');
      }

      if (decoded is! Map<String, dynamic> ||
          decoded['data'] is! Map ||
          (decoded['data'] as Map)['rake'] is! List) {
        throw Exception('Coach formation is unavailable for this station.');
      }

      if (!mounted) return;
      setState(() {
        _coachData = Map<String, dynamic>.from(decoded['data'] as Map);
        _loadingCoaches = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _coachError = _friendly(
          error,
          fallback: 'Coach positions are not available right now.',
        );
        _loadingCoaches = false;
      });
    }
  }

  Object? _redactPnrValue(Object? value) {
    const sensitiveKeys = {
      'pnr',
      'name',
      'passengername',
      'passenger_name',
      'mobile',
      'phone',
      'email',
      'address',
    };

    if (value is Map) {
      return {
        for (final entry in value.entries)
          entry.key.toString():
              sensitiveKeys.contains(
                entry.key.toString().toLowerCase().replaceAll(
                  RegExp(r'[^a-z]'),
                  '',
                ),
              )
              ? '[REDACTED]'
              : _redactPnrValue(entry.value),
      };
    }

    if (value is List) {
      return value.map(_redactPnrValue).toList();
    }

    return value;
  }

  Future<void> _loadPnr() async {
    final pnr = widget.pnr.trim();

    if (!RegExp(r'^\d{10}$').hasMatch(pnr)) {
      setState(() {
        _pnrError = 'A valid 10-digit PNR is not available on this ticket.';
      });
      return;
    }

    setState(() {
      _loadingPnr = true;
      _pnrError = null;
    });

    try {
      final result = await _post('/api/v1/pnr-details', {'pnr': pnr});

      // Temporary diagnostic: retain response structure, redact personal data.
      debugPrint(
        'TRIPLY_PNR_RESPONSE: ${const JsonEncoder.withIndent('  ').convert(_redactPnrValue(result))}',
      );

      if (!mounted) return;
      setState(() {
        _pnrData = _payload(result);
        _loadingPnr = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pnrError = _friendly(
          error,
          fallback: 'We could not check this booking right now.',
        );
        _loadingPnr = false;
      });
    }
  }

  void _reloadTimings() {
    _loadLive();
    _loadSchedule();
  }

  @override
  Widget build(BuildContext context) {
    final station = widget.stationCode.trim().toUpperCase();
    final data = TrainJourneyData(
      live: _live,
      schedule: _schedule,
      boardingCode: station,
      destinationCode: widget.destinationCode,
    );
    final formation = TrainFormation.fromRake(_coachData?['rake']);

    final rawStation = _coachData?['station'];
    final coachPlatform = rawStation is Map
        ? cleanText(rawStation['platform'])
        : '';

    final boardingFallback =
        station.isNotEmpty &&
            station == widget.originCode.trim().toUpperCase() &&
            widget.originName.trim().isNotEmpty
        ? formatStationName(widget.originName)
        : station;

    final trainName = data.trainName.isNotEmpty
        ? data.trainName
        : formatTrainName(widget.carrierName.trim());

    // Show the train's own route only when it differs from the passenger's
    // trip; otherwise it would just repeat the journey card above.
    var routeFrom = '';
    var routeTo = '';
    if (data.stops.isNotEmpty) {
      final sameStart = sameStation(
        codeA: widget.originCode,
        nameA: widget.originName,
        codeB: data.routeStart?.code ?? '',
        nameB: data.routeStartName,
      );
      final sameEnd = sameStation(
        codeA: widget.destinationCode,
        nameA: widget.destinationName,
        codeB: data.routeEnd?.code ?? '',
        nameB: data.routeEndName,
      );
      if (!(sameStart && sameEnd)) {
        routeFrom = data.routeStartName;
        routeTo = data.routeEndName;
      }
    }

    const gap = SizedBox(height: 14);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrainIdentityStrip(
          trainNumber: widget.trainNumber,
          trainName: trainName,
          routeFrom: routeFrom,
          routeTo: routeTo,
        ),
        gap,
        TrainLiveCard(
          data: data,
          loading: _loadingLive,
          error: _liveError,
          onRefresh: _loadLive,
        ),
        gap,
        TrainBoardingCard(
          data: data,
          hasStation: station.isNotEmpty,
          fallbackName: boardingFallback,
          fallbackPlatform: coachPlatform,
          loading: _loadingLive || _loadingSchedule,
          error: _liveError ?? _scheduleError,
          onRetry: _reloadTimings,
        ),
        gap,
        if (widget.destinationCode.trim().isNotEmpty) ...[
          TrainArrivalCard(
            data: data,
            fallbackName: widget.destinationName,
            loading: _loadingLive || _loadingSchedule,
            error: _liveError ?? _scheduleError,
            onRetry: _reloadTimings,
          ),
          gap,
        ],
        TrainFormationCard(
          formation: formation,
          bookedCode: bookedCoachCode(widget.coach),
          loading: _loadingCoaches,
          error: _coachError,
          reversal: _coachData?['reversal'] == true,
          onRetry: _loadCoaches,
        ),
        gap,
        TrainStopsCard(
          data: data,
          loading: _loadingLive || _loadingSchedule,
          error: _scheduleError ?? _liveError,
          destinationCode: widget.destinationCode,
          onRetry: _reloadTimings,
        ),
        gap,
        TrainBookingCard(
          passenger: widget.passenger,
          seat: widget.seat,
          pnr: widget.pnr.trim(),
          scannedStatus: widget.reservationStatus,
          pnrData: _pnrData,
          loading: _loadingPnr,
          error: _pnrError,
          onCheck: _loadPnr,
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            'Live railway information can change. Always confirm the platform '
            'and boarding details at the station.',
            style: TriplyType.caption,
          ),
        ),
      ],
    );
  }
}
