import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:android_file_picker/android_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute, kDebugMode, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart' as mlkit;
import 'package:google_mlkit_commons/google_mlkit_commons.dart' as mlcommons;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/triply_config.dart';
import '../../core/theme/triply_tokens.dart';
import 'ticket_models.dart';
import 'ticket_motion.dart';
import 'ticket_image_scanner.dart';
import 'ticket_qr_parser.dart';
import 'ticket_readonly_card.dart';
import 'ticket_review_form.dart';

/// Radius shared by the camera preview and the result card.
const double _kSurfaceRadius = 20;

/// Camera height once something has been captured.
const double _kCapturedHeight = 72;

/// Smallest live camera, and the room kept below it for the upload control.
const double _kMinCameraHeight = 280;
const double _kUploadAreaHeight = 122;
const double _kUploadErrorHeight = 112;
const double _kUploadProgressExtra = 20;

/// Largest ticket file accepted. Matches the backend limit, so a too-large
/// file is refused on the phone instead of after a slow upload.
const int _kMaxUploadBytes = 15 * 1024 * 1024;

const List<String> _kAllowedExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

/// Runs CPU-intensive QR image processing away from the UI isolate.
Set<String> _scanInBackground((Uint8List, int) job) {
  return scanQrPayloads(
    job.$1,
    budget: Duration(milliseconds: job.$2),
  );
}


/// Where an uploaded ticket is in its journey. Each stage has its own
/// message, so the screen never says "Opening files…" while it is really
/// uploading or reading the ticket.
enum _Stage { idle, picking, reading }

/// Add a ticket by scanning its QR code / barcode, or by uploading a file.
class TicketScannerScreen extends StatefulWidget {
  const TicketScannerScreen({super.key});

  @override
  State<TicketScannerScreen> createState() => _TicketScannerScreenState();
}

class _TicketScannerScreenState extends State<TicketScannerScreen>
    with SingleTickerProviderStateMixin {
  late final MobileScannerController _cameraController =
      MobileScannerController(
        facing: CameraFacing.back,
        detectionSpeed: DetectionSpeed.normal,
      );

  /// Drives the scan line that sweeps up and down inside the frame.
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  bool _hasResult = false;
  String? _fileName;
  bool _isBarcode = false;
  TicketDraft? _ticketDraft;
  bool _savingTicket = false;
  bool _ticketSaved = false;
  bool _isEditingTicket = false;
  Map<String, String> _ticketErrors = {};
  bool _arrivalLoading = false;
  String? _arrivalTime;
  String? _arrivalDate;
  String? _arrivalDestination;
  String? _arrivalRoute;
  String? _arrivalMessage;

  // Upload flow.
  _Stage _stage = _Stage.idle;
  String? _uploadError;
  PlatformFile? _pickedFile;

  // Review flow.

  bool get _isBusy => _stage != _Stage.idle;

  @override
  void initState() {
    super.initState();
    _sweep.repeat(reverse: true);
    _recoverLostPick();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasResult || _isBusy) return;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.trim().isNotEmpty) {
        _handleQrPayload(value.trim(), format: barcode.format.toString());
        return;
      }
    }
  }

  /// Shared processing path for camera and uploaded-file QR codes.
  void _handleQrPayload(String payload, {String? format}) {
    final draft = TicketQrParser.parse(payload);

    if (kDebugMode) {
      debugPrint('');
      debugPrint('========== TRIPLY QR DEBUG ==========');
      debugPrint('[QR] Format: ${format ?? 'uploaded file'}');
      debugPrint('[QR] Raw value:');
      debugPrint(payload);

      if (draft == null) {
        debugPrint('[QR] Parsing result: NOT RECOGNISED');
        debugPrint('[QR] No ticket fields extracted.');
      } else {
        debugPrint('[QR] Parsing result: SUCCESS');
        debugPrint('[QR] Transport: ${draft.transport}');
        debugPrint('[QR] Extracted fields:');
        draft.values.forEach((key, fieldValue) {
          debugPrint('  $key: $fieldValue');
        });
        debugPrint('[QR] Date: ${draft.date}');
        debugPrint('[QR] Time: ${draft.time}');
        debugPrint(
          '[QR] Reservation status: '
          '${draft.extras.where((e) => e.label == 'Reservation status').map((e) => e.value).firstOrNull ?? 'Not detected'}',
        );
      }

      debugPrint('=====================================');
      debugPrint('');
    }

    _sweep.stop();
    setState(() {
      _hasResult = true;
      _isBarcode = true;
      _ticketDraft = draft;
      _ticketSaved = false;
      _fileName = null;
      _pickedFile = null;
      _stage = _Stage.idle;
      _uploadError = null;
      _arrivalLoading =
          draft?.transport == TicketTransport.train ||
          draft?.transport == TicketTransport.flight;
      _arrivalTime = null;
      _arrivalDate = _formatArrivalDate(draft?.date);
      _arrivalDestination =
          draft?.values['destination'] ?? draft?.values['destination_code'];
      _arrivalRoute = null;
      _arrivalMessage = null;
    });

    if (draft?.transport == TicketTransport.train) {
      _loadDestinationArrival(
        trainNumber: draft?.values['service_number'] ?? '',
        boardingCode: draft?.values['origin_code'] ?? '',
        destinationCode: draft?.values['destination_code'] ?? '',
      );
    } else if (draft?.transport == TicketTransport.flight) {
      _loadFlightDestinationArrival(
        flightNumber: draft?.values['service_number'] ?? '',
        carrier: draft?.values['operator'] ?? draft?.values['carrier'] ?? '',
        departureDate: draft?.date,
      );
    }
  }

  // ---- Picking and uploading ------------------------------------------

  /// Android can destroy this activity while the system file picker is open
  /// (low memory, "Don't keep activities"). The pending `pickFile()` call
  /// then never completes, which is what made the screen look stuck. The
  /// plugin keeps the result, so it is collected here when the screen starts.
  Future<void> _recoverLostPick() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final platform = FilePickerPlatform.instance;
      if (platform is! FilePickerAndroid) return;
      final lost = await platform.retrieveLostData();
      if (lost == null || !mounted || _isBusy || _hasResult) return;

      if (lost.exception != null) {
        _showUploadError(
          'Android closed Triply while you were choosing a file, and the '
          'file could not be recovered. Please choose it again.',
        );
        return;
      }
      if (lost.files.isEmpty) return;
      await _processFile(lost.files.first);
    } catch (error) {
      if (kDebugMode) debugPrint('Lost-pick recovery failed: $error');
    }
  }

  Future<void> _pickTicket() async {
    if (_isBusy) return;

    setState(() {
      _stage = _Stage.picking;
      _uploadError = null;
    });

    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _kAllowedExtensions,
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showUploadError(
        error.code == 'already_active'
            ? 'The file picker is already open. Close it and try again.'
            : 'Could not open the file picker. Please try again.',
      );
      return;
    } catch (_) {
      if (!mounted) return;
      _showUploadError('Could not open the file picker. Please try again.');
      return;
    }

    if (!mounted) return;
    if (picked == null) {
      setState(() => _stage = _Stage.idle);
      return;
    }
    await _processFile(picked);
  }

  /// Validates and reads the selected attachment before opening manual entry.
  Future<void> _processFile(PlatformFile picked) async {
    _pickedFile = picked;

    setState(() {
      _stage = _Stage.reading;
      _uploadError = null;
      _fileName = picked.name;
    });

    try {
      final extension = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : '';
      if (!_kAllowedExtensions.contains(extension)) {
        throw const FormatException(
          'Please choose a PDF, JPG, JPEG or PNG file.',
        );
      }

      final size = await picked.length();
      if (kDebugMode) {
        debugPrint('[Ticket upload] File: ${picked.name}, '
            'extension: $extension, bytes: $size');
      }
      if (!mounted || _stage != _Stage.reading) return;

      if (size == null || size == 0) {
        throw const FormatException(
          'That file is empty or unreadable. Please choose another one.',
        );
      }
      if (size > _kMaxUploadBytes) {
        throw const FormatException(
          'That file is larger than 15 MB. Please choose a smaller one.',
        );
      }

      final bytes = await picked.readAsBytes().timeout(
        const Duration(seconds: 30),
      );

      if (!mounted || _stage != _Stage.reading) return;
      if (bytes.isEmpty) {
        throw const FormatException(
          'That file is empty. Please choose another one.',
        );
      }

      if (kDebugMode) {
        debugPrint('[Ticket upload] File read successfully: ${bytes.length} bytes');
        debugPrint('[Ticket upload] Starting decoder for .$extension');
      }

      final payloads = extension == 'pdf'
          ? await _scanPdfBytes(bytes, picked.name)
          : await _scanImageBytes(bytes, extension);

      if (kDebugMode) {
        debugPrint('[Ticket upload] Decoder finished: '
            '${payloads.length} distinct payload(s) found');
      }
      if (!mounted || _stage != _Stage.reading) return;

      if (payloads.length > 1) {
        throw const FormatException(
          'Multiple different QR codes were found. Please upload a file '
          'containing only one ticket QR code.',
        );
      }

      if (payloads.length == 1) {
        _handleQrPayload(payloads.single, format: 'uploaded $extension');
        return;
      }

      if (kDebugMode) {
        debugPrint('[Ticket upload] No barcode payload detected; '
            'showing manual-entry fallback.');
      }

      // Preserve the existing manual-entry fallback when no QR is found.
      _sweep.stop();
      setState(() {
        _hasResult = true;
        _isBarcode = false;
        _fileName = picked.name;
        _stage = _Stage.idle;
        _pickedFile = null;
      });
    } on TimeoutException {
      if (!mounted) return;
      _showUploadError(
        'Reading the file took too long. If it is stored in the cloud, '
        'download it first and try again.',
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      _showUploadError(error.message);
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('[Ticket upload] Processing failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (!mounted) return;
      _showUploadError('Could not read that file. Please choose it again.');
    }
  }

  /// Scans uploaded image bytes with ML Kit, falling back to ZXing.
  Future<Set<String>> _scanImageBytes(
    Uint8List bytes,
    String extension, {
    Duration budget = const Duration(seconds: 12),
  }) async {
    final mlKitPayloads = await _scanBytesWithMlKit(bytes, extension);

    if (mlKitPayloads.isNotEmpty) {
      if (kDebugMode) {
        debugPrint('[Ticket upload] ML Kit found '
            '${mlKitPayloads.length} barcode payload(s).');
      }
      return mlKitPayloads;
    }

    if (budget <= Duration.zero) {
      return <String>{};
    }

    final fallback = await compute(
      _scanInBackground,
      (bytes, budget.inMilliseconds),
    );

    if (kDebugMode) {
      debugPrint('[Ticket upload] ZXing multipass found '
          '${fallback.length} distinct QR payload(s).');
    }

    return fallback;
  }

  /// Uses Google's native ML Kit detector on the original image bytes.
  Future<Set<String>> _scanBytesWithMlKit(
    Uint8List bytes,
    String extension,
  ) async {
    final safeExtension =
        extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final file = File(
      '${Directory.systemTemp.path}/triply-qr-'
      '${DateTime.now().microsecondsSinceEpoch}.$safeExtension',
    );

    // Accept every ML Kit barcode format, not only QR codes.
    final scanner = mlkit.BarcodeScanner();

    try {
      await file.writeAsBytes(bytes, flush: true);
      final inputImage = mlcommons.InputImage.fromFilePath(file.path);
      final barcodes = await scanner.processImage(inputImage);

      if (kDebugMode) {
        debugPrint('[Ticket upload] ML Kit detected '
            '${barcodes.length} barcode(s).');
        for (final barcode in barcodes) {
          debugPrint('[Ticket upload] Barcode format: '
              '${barcode.format}; raw payload length: '
              '${barcode.rawValue?.length ?? 0}');
        }
      }

      return barcodes
          .map((barcode) => barcode.rawValue?.trim() ?? '')
          .where((value) => value.isNotEmpty)
          .toSet();
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('[Ticket upload] ML Kit scan failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      return <String>{};
    } finally {
      try {
        await scanner.close();
      } catch (error) {
        if (kDebugMode) {
          debugPrint('[Ticket upload] ML Kit cleanup warning: $error');
        }
      }

      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (error) {
        if (kDebugMode) {
          debugPrint('[Ticket upload] Temporary file cleanup warning: $error');
        }
      }
    }
  }

  /// Renders each PDF page to PNG and scans it for QR codes.
  Future<Set<String>> _scanPdfBytes(
    Uint8List bytes,
    String fileName,
  ) async {
    final document = await PdfDocument.openData(
      bytes,
      sourceName:
          'triply-upload-${DateTime.now().microsecondsSinceEpoch}-$fileName',
    );

    final payloads = <String>{};
    final scanClock = Stopwatch()..start();

    try {
      final pages = document.pages;

      if (kDebugMode) {
        debugPrint('[Ticket upload] PDF opened: ${pages.length} page(s)');
      }

      if (pages.isEmpty) {
        throw const FormatException('The PDF contains no readable pages.');
      }

      if (pages.length > 30) {
        throw const FormatException(
          'This PDF has more than 30 pages. Please split it into smaller '
          'files and upload the section containing your ticket.',
        );
      }

      for (var index = 0; index < pages.length; index++) {
        if (!mounted || _stage != _Stage.reading) break;

        final page = pages[index];
        final longestSide = math.max(page.width, page.height);
        if (longestSide <= 0) continue;

        final scale = 1800.0 / longestSide;
        final image = await page.renderForDisplay(
          fullWidth: page.width * scale,
          fullHeight: page.height * scale,
        );

        if (image == null) continue;

        try {
          final png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (png == null) continue;

          final pngBytes = png.buffer.asUint8List(
            png.offsetInBytes,
            png.lengthInBytes,
          );

          final remaining = const Duration(seconds: 30) -
              scanClock.elapsed;

          final pagePayloads = await _scanImageBytes(
            pngBytes,
            'png',
            budget: remaining > Duration.zero
                ? (remaining < const Duration(seconds: 8)
                    ? remaining
                    : const Duration(seconds: 8))
                : Duration.zero,
          );
          payloads.addAll(pagePayloads);

          if (kDebugMode) {
            debugPrint('[Ticket upload] PDF page ${index + 1}: '
                '${pagePayloads.length} QR payload(s)');
          }
        } finally {
          image.dispose();
        }

        if (payloads.length > 1) break;
      }

      return payloads;
    } finally {
      await document.dispose();
    }
  }

  void _showUploadError(String error) {
    setState(() {
      _stage = _Stage.idle;
      _uploadError = error;
    });
  }

  void _cancelUpload() {
    if (_stage == _Stage.picking) return;
    setState(() {
      _stage = _Stage.idle;
    });
  }

  void _retryUpload() {
    final file = _pickedFile;
    if (file == null) {
      _pickTicket();
    } else {
      _processFile(file);
    }
  }

  Future<void> _loadDestinationArrival({
    required String trainNumber,
    required String boardingCode,
    required String destinationCode,
  }) async {
    // The ticket this lookup belongs to. A reply that arrives after "Scan
    // another" must not be applied to the next one.
    final ticket = _ticketDraft;
    final train = trainNumber.trim();
    final boarding = boardingCode.trim().toUpperCase();
    final destination = destinationCode.trim().toUpperCase();

    if (train.isEmpty || destination.isEmpty) {
      if (!mounted) return;
      setState(() {
        _arrivalLoading = false;
        _arrivalMessage = 'Train or destination details were not detected.';
      });
      return;
    }

    try {
      final response = await http
          .post(
            Uri.parse('https://lokox.devh.in/api/v1/train/schedule'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Origin': 'https://loko.devh.in',
              'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
            },
            body: jsonEncode({
              'train': train,
              if (boarding.isNotEmpty) 'src_st': boarding,
              'dst_st': destination,
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Schedule request failed (${response.statusCode}).');
      }

      final decoded = jsonDecode(response.body);
      dynamic payload = decoded;
      if (decoded is Map && decoded['data'] is Map) {
        payload = decoded['data'];
      }

      final stations = payload is Map ? payload['stations'] : null;
      String? arrival;

      if (stations is List) {
        for (final item in stations) {
          if (item is! Map) continue;
          final code = (item['code'] ?? item['station_code'] ?? '')
              .toString()
              .trim()
              .toUpperCase();

          if (code != destination) continue;

          final value =
              item['arr_time'] ??
              item['arrival_time'] ??
              item['scheduled_arrival'];
          final text = value?.toString().trim();

          if (text != null && text.isNotEmpty && text.toLowerCase() != 'null') {
            arrival = text;
          }
          break;
        }
      }

      if (!mounted || !identical(ticket, _ticketDraft)) return;
      setState(() {
        _arrivalTime = arrival;
        _arrivalLoading = false;
        _arrivalMessage = arrival == null
            ? 'Scheduled arrival is not available for $destination.'
            : null;
      });
    } catch (error) {
      if (!mounted || !identical(ticket, _ticketDraft)) return;
      if (kDebugMode) {
        debugPrint('[QR] Destination arrival lookup failed: $error');
      }
      setState(() {
        _arrivalLoading = false;
        _arrivalMessage = 'Could not load the scheduled arrival. Check your connection and try again.';
      });
    }
  }

  String? _flightRawValue(dynamic value) {
    if (value is Map) {
      value = value['local'] ?? value['utc'];
    }
    if (value == null) return null;
    final result = value.toString().trim();
    return result.isEmpty ? null : result;
  }

  DateTime? _flightDateTime(dynamic value) {
    final raw = _flightRawValue(value);
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  String? _flightDisplayTime(dynamic value) {
    final raw = _flightRawValue(value);
    if (raw == null) return null;

    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      final local = parsed.toLocal();
      final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
      final minute = local.minute.toString().padLeft(2, '0');
      return '$hour:$minute ${local.hour >= 12 ? 'PM' : 'AM'}';
    }

    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw);
    if (match == null) return raw;
    final hour = int.parse(match.group(1)!);
    final minute = match.group(2)!;
    if (hour > 23) return raw;
    return '${hour % 12 == 0 ? 12 : hour % 12}:$minute ${hour >= 12 ? 'PM' : 'AM'}';
  }

  Future<void> _loadFlightDestinationArrival({
    required String flightNumber,
    required String carrier,
    required DateTime? departureDate,
  }) async {
    // The ticket this lookup belongs to. A reply that arrives after "Scan
    // another" must not be applied to the next one.
    final ticket = _ticketDraft;
    final rawFlight = flightNumber.trim().toUpperCase();
    final combined = rawFlight.contains(' ')
        ? rawFlight
        : '${carrier.trim().toUpperCase()} $rawFlight'.trim();

    final match = RegExp(r'^([A-Z0-9]{2,3})\s*(\d{1,5}[A-Z]?)$')
        .firstMatch(combined.replaceAll(RegExp(r'\s+'), ' '));

    if (match == null || departureDate == null) {
      if (!mounted) return;
      setState(() {
        _arrivalLoading = false;
        _arrivalMessage =
            'Airline, flight number or departure date was not detected.';
      });
      return;
    }

    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        throw Exception('Please sign in again to track this flight.');
      }

      final base = TriplyConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final date =
          '${departureDate.year.toString().padLeft(4, '0')}-'
          '${departureDate.month.toString().padLeft(2, '0')}-'
          '${departureDate.day.toString().padLeft(2, '0')}';

      final uri = Uri.parse(
        '$base/flights/${Uri.encodeComponent(match.group(1)!)}'
        '/${Uri.encodeComponent(match.group(2)!)}',
      ).replace(queryParameters: {'departure_date': date});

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
        throw Exception('Flight information response was incomplete.');
      }

      final flight = Map<String, dynamic>.from(decoded['flight'] as Map);
      final route = flight['route'] is Map ? flight['route'] as Map : {};
      final departure = route['departure'] is Map
          ? route['departure'] as Map
          : {};
      final arrival = route['arrival'] is Map ? route['arrival'] as Map : {};

      final scheduledDepartureTime = departure['time'] is Map
          ? (departure['time'] as Map)['local'] ??
                (departure['time'] as Map)['utc']
          : departure['time'];
      final parsedDepartureDateTime = _flightDateTime(scheduledDepartureTime);
      final scheduledDepartureClockTime = parsedDepartureDateTime != null
          ? ClockTime(
              parsedDepartureDateTime.hour,
              parsedDepartureDateTime.minute,
            )
          : ClockTime.tryParse(_flightRawValue(scheduledDepartureTime));

      final scheduledTime = arrival['time'] is Map
          ? (arrival['time'] as Map)['local'] ?? (arrival['time'] as Map)['utc']
          : null;
      final scheduledDate = arrival['date'] is Map
          ? (arrival['date'] as Map)['local'] ?? (arrival['date'] as Map)['utc']
          : null;

      final scheduledDateTime = _flightDateTime(scheduledTime);
      final scheduledDisplayTime = _flightDisplayTime(scheduledTime);

      final dateTimeFromDate = _flightDateTime(scheduledDate);
      final arrivalDate = scheduledDateTime ?? dateTimeFromDate;

      final destinationCode = arrival['code']?.toString().trim() ?? '';
      final originLabel = _flightAirportLabel(departure);
      final destinationLabel = _flightAirportLabel(arrival);
      final routeLabel = originLabel.isNotEmpty && destinationLabel.isNotEmpty
          ? '$originLabel → $destinationLabel'
          : null;

      if (!mounted || !identical(ticket, _ticketDraft)) return;
      setState(() {
        _arrivalDate = _formatArrivalDate(arrivalDate) ?? _arrivalDate;
        _arrivalTime = scheduledDisplayTime;
        _arrivalRoute = routeLabel;
        final draft = _ticketDraft;
        if (draft != null) {
          // Use the scheduled departure from flight lookup only when the
          // ticket QR did not already provide a departure time.
          draft.time ??= scheduledDepartureClockTime;

          final originCity = _flightAirportCity(departure);
          final destinationCity = _flightAirportCity(arrival);
          if (originCity != null &&
              (draft.values['origin'] ?? '').trim().isEmpty) {
            draft.values['origin'] = originCity;
          }
          if (destinationCity != null &&
              (draft.values['destination'] ?? '').trim().isEmpty) {
            draft.values['destination'] = destinationCity;
          }
        }
        if (destinationLabel.isNotEmpty) {
          _arrivalDestination = destinationLabel;
        } else if (destinationCode.isNotEmpty) {
          _arrivalDestination = destinationCode;
        }
        _arrivalLoading = false;
        _arrivalMessage = _arrivalTime == null
            ? 'Arrival time is not available for this flight.'
            : null;
      });
    } catch (error) {
      if (!mounted || !identical(ticket, _ticketDraft)) return;
      if (kDebugMode) {
        debugPrint('[QR] Flight arrival lookup failed: $error');
      }
      setState(() {
        _arrivalLoading = false;
        _arrivalMessage = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _scanAgain() {
    _sweep.repeat(reverse: true);
    setState(() {
      _hasResult = false;
      _fileName = null;
      _isBarcode = false;
      _ticketDraft = null;
      _savingTicket = false;
      _ticketSaved = false;
      _isEditingTicket = false;
      _ticketErrors = {};
      _arrivalLoading = false;
      _arrivalTime = null;
      _arrivalDate = null;
      _arrivalDestination = null;
      _arrivalMessage = null;
      _stage = _Stage.idle;
      _uploadError = null;
      _pickedFile = null;
    });
  }

  /// Asks the camera to start again after a permission or start-up error.
  Future<void> _retryCamera() async {
    try {
      await _cameraController.start();
    } catch (error) {
      debugPrint('Camera restart failed: $error');
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    _cameraController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TriplyColors.canvas,
      appBar: AppBar(
        backgroundColor: TriplyColors.canvas,
        foregroundColor: TriplyColors.navy,
        title: const Text(
          'Add a ticket',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
            color: TriplyColors.navy,
          ),
        ),
      ),
      bottomNavigationBar: _hasResult && _ticketDraft != null
          ? _buildActionBar()
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: TriplySpacing.maxContentWidth + 2 * TriplySpacing.lg,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  TriplySpacing.lg,
                  TriplySpacing.xs,
                  TriplySpacing.lg,
                  TriplySpacing.md,
                ),
                children: [
                  _buildCamera(_cameraHeight(context, constraints)),
                  if (!_hasResult) ...[
                    const SizedBox(height: TriplySpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: Divider(
                            color: TriplyColors.inkMuted.withValues(alpha: 0.3),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: TriplySpacing.md,
                          ),
                          child: Text(
                            'OR',
                            style: TriplyType.caption.copyWith(
                              color: TriplyColors.inkMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: TriplyColors.inkMuted.withValues(alpha: 0.3),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: TriplySpacing.md),
                  ],
                  AnimatedSwitcher(
                    duration: TriplyMotion.of(context),
                    switchInCurve: TriplyMotion.curve,
                    transitionBuilder: fadeRiseTransition,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    child: _hasResult ? _buildResult() : _buildUpload(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Camera ---------------------------------------------------------

  /// The live camera takes the free height; a capture shrinks it to a strip.
  double _cameraHeight(BuildContext context, BoxConstraints constraints) {
    if (_hasResult) return _kCapturedHeight;
    final width = constraints.maxWidth - 2 * TriplySpacing.lg;
    final tallest = (width * 1.35).clamp(_kMinCameraHeight, double.infinity);
    // Leave room for whatever is showing below, so the upload button stays
    // on screen.
    var below = _kUploadAreaHeight;
    if (_stage == _Stage.reading) {
      below += _kUploadProgressExtra;
    } else if (_uploadError != null) {
      below += _kUploadErrorHeight;
    }
    below = MediaQuery.textScalerOf(context).scale(below);
    return (constraints.maxHeight - below).clamp(_kMinCameraHeight, tallest);
  }

  Widget _buildCamera(double height) {
    return AnimatedContainer(
      duration: TriplyMotion.of(context),
      curve: TriplyMotion.curve,
      height: height,
      decoration: BoxDecoration(
        color: TriplyColors.navy,
        borderRadius: BorderRadius.circular(_kSurfaceRadius),
        boxShadow: TriplyShadows.card,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_kSurfaceRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Covered by the captured strip, so hide its controls too.
            ExcludeFocus(
              excluding: _hasResult,
              child: ExcludeSemantics(
                excluding: _hasResult,
                child: MobileScanner(
                  controller: _cameraController,
                  fit: BoxFit.cover,
                  onDetect: _onDetect,
                  placeholderBuilder: (context) => const _CameraStarting(),
                  errorBuilder: (context, error) =>
                      _CameraProblem(error: error, onRetry: _retryCamera),
                ),
              ),
            ),
            // Guidance is only drawn while the camera is actually live,
            // so it never sits on top of the loading or error states.
            if (!_hasResult)
              ValueListenableBuilder<MobileScannerState>(
                valueListenable: _cameraController,
                builder: (context, state, _) {
                  if (!state.isRunning) return const SizedBox.shrink();
                  return RepaintBoundary(
                    child: _ScanGuide(
                      sweep: TriplyMotion.reduced(context)
                          ? const AlwaysStoppedAnimation<double>(0.5)
                          : _sweep,
                    ),
                  );
                },
              ),
            if (_hasResult)
              _CapturedOverlay(
                isBarcode: _isBarcode,
                // Without a draft, the empty state below offers this instead.
                onScanAgain: _ticketDraft == null ? null : _scanAgain,
              ),
          ],
        ),
      ),
    );
  }

  // ---- Below the camera -----------------------------------------------

  Widget _buildUpload() {
    final error = _uploadError;

    return Column(
      key: const ValueKey('upload'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_stage == _Stage.reading)
          FadeSlideIn(child: _buildProgress())
        else ...[
          if (error != null) ...[
            FadeSlideIn(child: _buildUploadError(error)),
            const SizedBox(height: TriplySpacing.sm),
          ],
          PressScale(
            enabled: !_isBusy,
            child: OutlinedButton.icon(
              onPressed: _isBusy ? null : _pickTicket,
              icon: _stage == _Stage.picking
                  ? const SizedBox(
                      width: TriplyIconSize.sm,
                      height: TriplyIconSize.sm,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: TriplyColors.skyDeep,
                        semanticsLabel: 'Opening files',
                      ),
                    )
                  : const Icon(Icons.upload_file_rounded),
              label: Text(
                _stage == _Stage.picking
                    ? 'Opening files…'
                    : error != null
                    ? 'Choose another file'
                    : 'Upload PDF or image',
              ),
            ),
          ),
        ],
        const SizedBox(height: TriplySpacing.xs),
        Text(
          'PDF, JPG, JPEG, PNG · up to 15 MB',
          textAlign: TextAlign.center,
          style: TriplyType.caption.copyWith(color: TriplyColors.inkFaint),
        ),
      ],
    );
  }

  Widget _buildProgress() {
    return Container(
      padding: const EdgeInsets.only(
        left: TriplySpacing.md,
        right: TriplySpacing.xxs,
        top: TriplySpacing.xxs,
        bottom: TriplySpacing.xs,
      ),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(TriplyRadii.control),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.insert_drive_file_outlined,
                color: TriplyNoticePalette.info.icon,
              ),
              const SizedBox(width: TriplySpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Preparing your attachment…',
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_fileName != null)
                      Text(
                        _fileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.caption,
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _cancelUpload,
                tooltip: 'Cancel',
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(right: TriplySpacing.sm),
            child: LinearProgressIndicator(
              minHeight: 4,
              color: TriplyColors.skyDeep,
              backgroundColor: TriplyColors.skyTint,
              semanticsLabel: 'Preparing attachment',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadError(String error) {
    const palette = TriplyNoticePalette.error;

    return Container(
      padding: const EdgeInsets.all(TriplySpacing.sm),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(TriplyRadii.control),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: TriplyIconSize.md,
            color: palette.icon,
          ),
          const SizedBox(width: TriplySpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Could not prepare your attachment',
                  style: TriplyType.bodySm.copyWith(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  error,
                  style: TriplyType.caption.copyWith(color: palette.text),
                ),
              ],
            ),
          ),
          if (_pickedFile != null)
            IconButton(
              onPressed: _retryUpload,
              tooltip: 'Try again',
              icon: Icon(Icons.refresh_rounded, color: palette.icon),
            ),
        ],
      ),
    );
  }

  String? _formatArrivalDate(DateTime? date) =>
      date == null ? null : formatTicketDate(date);

  String? _flightAirportCity(Map airport) {
    final city = airport['cityName']?.toString().trim() ?? '';
    return city.isEmpty ? null : city;
  }

  String _flightAirportLabel(Map airport) {
    final code = airport['code']?.toString().trim().toUpperCase() ?? '';
    final city = _flightAirportCity(airport) ?? '';
    final name = airport['name']?.toString().trim() ?? '';
    final label = city.isNotEmpty ? city : name;
    if (label.isEmpty) return code;
    return code.isEmpty ? label : '$label ($code)';
  }

  String _formatArrivalTime(String time) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time.trim());
    if (match == null) return time;
    final hour = int.parse(match.group(1)!);
    final minute = match.group(2)!;
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    return '$displayHour:$minute $period';
  }

  void _onTicketEdited(String key) {
    setState(() => _ticketErrors.remove(key));
  }

  void _finishTicketEditing() {
    final draft = _ticketDraft;
    if (draft == null) return;
    final errors = draft.validate();
    if (errors.isNotEmpty) {
      setState(() => _ticketErrors = errors);
      return;
    }
    setState(() {
      _ticketErrors = {};
      _isEditingTicket = false;
    });
  }

  Future<void> _saveScannedTicket() async {
    final draft = _ticketDraft;
    if (draft == null || _savingTicket || _ticketSaved) return;

    final errors = draft.validate();
    if (errors.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot save this ticket:\n${errors.values.join('\n')}',
          ),
        ),
      );
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in before saving a ticket.')),
      );
      return;
    }

    setState(() => _savingTicket = true);

    try {
      final existing = await client
          .from('trips')
          .select('id')
          .match(draft.duplicateFilter(user.id))
          .limit(1);

      if (!mounted) return;

      if (existing.isNotEmpty) {
        showSavedConfirmation(context);
        Navigator.of(context).pop(true);
        return;
      }

      final row = draft.toTripRow(userId: user.id, now: DateTime.now());

      await client.from('trips').insert(row);

      if (!mounted) return;

      showSavedConfirmation(context);
      Navigator.of(context).pop(true);
    } catch (error, stackTrace) {
      debugPrint('Ticket save failed: $error');
      debugPrint(stackTrace.toString());

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save ticket: $error')));
    } finally {
      if (mounted) setState(() => _savingTicket = false);
    }
  }

  bool get _hasArrivalInfo =>
      _arrivalLoading || _arrivalTime != null || _arrivalMessage != null;

  Widget _buildResult() {
    final draft = _ticketDraft;

    return Column(
      key: const ValueKey('result-json'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (draft == null) ...[
          if (_hasArrivalInfo) _buildArrivalPanel(),
          FadeSlideIn(child: _buildUnrecognised()),
        ] else
          AnimatedSwitcher(
            duration: TriplyMotion.of(context),
            switchInCurve: TriplyMotion.curve,
            transitionBuilder: fadeRiseTransition,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: _isEditingTicket ? _buildEditor(draft) : _buildViewer(draft),
          ),
      ],
    );
  }

  Widget _buildEditor(TicketDraft draft) {
    return Column(
      key: const ValueKey('edit'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hasArrivalInfo) ...[
          _buildArrivalPanel(),
          const SizedBox(height: TriplySpacing.sm),
        ],
        TicketReviewForm(
          draft: draft,
          errors: _ticketErrors,
          onEdited: _onTicketEdited,
        ),
      ],
    );
  }

  Widget _buildViewer(TicketDraft draft) {
    return TicketReadonlyCard(
      key: const ValueKey('view'),
      draft: draft,
      onEdit: _ticketSaved
          ? null
          : () => setState(() => _isEditingTicket = true),
      arrival: _hasArrivalInfo ? _buildArrival() : null,
    );
  }

  /// The arrival on its own tinted surface, for use outside the ticket card.
  Widget _buildArrivalPanel() {
    return Container(
      padding: const EdgeInsets.all(TriplySpacing.sm),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(TriplyRadii.control),
      ),
      child: _buildArrival(),
    );
  }

  Widget _buildArrival() {
    final draft = _ticketDraft;
    String value(String key) => (draft?.values[key] ?? '').trim();
    String place(String key, String codeKey) => [
      value(key),
      if (value(codeKey).isNotEmpty) '(${value(codeKey)})',
    ].where((part) => part.isNotEmpty).join(' ');

    final origin = place('origin', 'origin_code');
    final destination = place('destination', 'destination_code');

    final cardVisible = draft != null && !_isEditingTicket;
    final route = _arrivalRoute ?? '';
    final showRoute =
        route.isNotEmpty && !(cardVisible && route == '$origin → $destination');
    final arrivalDestination = (_arrivalDestination ?? '').trim();
    final showDestination =
        _arrivalRoute == null &&
        arrivalDestination.isNotEmpty &&
        !(cardVisible &&
            [
              destination,
              value('destination'),
              value('destination_code'),
            ].contains(arrivalDestination));

    return FadeSlideIn(
      key: ValueKey(_arrivalLoading),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                draft?.transport == TicketTransport.flight
                    ? Icons.flight_land_rounded
                    : draft?.transport == TicketTransport.train
                    ? Icons.flag_rounded
                    : draft?.transport == TicketTransport.bus
                    ? Icons.flag_rounded
                    : Icons.location_on_rounded,
                size: TriplyIconSize.sm,
                color: TriplyColors.skyDeep,
              ),
              const SizedBox(width: TriplySpacing.xs),
              Text(
                'Scheduled arrival',
                style: TriplyType.caption.copyWith(
                  color: TriplyColors.inkMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: TriplySpacing.xs),
          if (_arrivalLoading)
            const Padding(
              padding: EdgeInsets.only(top: TriplySpacing.xxs),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Flexible(child: Text('Checking arrival time…')),
                ],
              ),
            )
          else if (_arrivalTime != null)
            Row(
              children: [
                if (_arrivalDate != null)
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: TriplyIconSize.sm,
                          color: TriplyColors.skyDeep,
                        ),
                        const SizedBox(width: TriplySpacing.xs),
                        Flexible(
                          child: Text(
                            _arrivalDate!,
                            style: TriplyType.bodySm.copyWith(
                              color: TriplyColors.navy,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: TriplyIconSize.sm,
                          color: TriplyColors.skyDeep,
                        ),
                        const SizedBox(width: TriplySpacing.xs),
                        Text(
                          _formatArrivalTime(_arrivalTime!),
                          style: TriplyType.bodySm.copyWith(
                            color: TriplyColors.navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          else
            Text(
              _arrivalMessage ?? 'Arrival unavailable',
              style: TriplyType.bodySm,
            ),
          if (showRoute)
            Text(
              route,
              style: TriplyType.bodySm.copyWith(fontWeight: FontWeight.w600),
            ),
          if (showDestination)
            Text(arrivalDestination, style: TriplyType.bodySm),
        ],
      ),
    );
  }

  /// A code that could not be read, or a file with no extracted details.
  Widget _buildUnrecognised() {
    const palette = TriplyNoticePalette.warning;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TriplySpacing.lg),
      child: Column(
        children: [
          Container(
            width: TriplyIconSize.hero,
            height: TriplyIconSize.hero,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.iconBackground,
            ),
            child: Icon(
              _isBarcode ? Icons.qr_code_2_rounded : Icons.description_outlined,
              size: TriplyIconSize.lg,
              color: palette.icon,
            ),
          ),
          const SizedBox(height: TriplySpacing.sm),
          Text(
            _isBarcode ? 'Ticket not recognised' : 'Details not extracted yet',
            textAlign: TextAlign.center,
            style: TriplyType.title.copyWith(color: TriplyColors.navy),
          ),
          if (!_isBarcode)
            Text(
              _fileName ?? 'ticket',
              textAlign: TextAlign.center,
              style: TriplyType.caption,
            ),
          const SizedBox(height: TriplySpacing.md),
          PressScale(
            child: OutlinedButton.icon(
              onPressed: _scanAgain,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan another ticket'),
            ),
          ),
        ],
      ),
    );
  }

  /// The one primary action, pinned where it is always in reach.
  Widget _buildActionBar() {
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: TriplySpacing.maxContentWidth + 2 * TriplySpacing.lg,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              TriplySpacing.lg,
              TriplySpacing.xs,
              TriplySpacing.lg,
              TriplySpacing.sm,
            ),
            child: FadeSlideIn(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The field with the problem may be scrolled out of view.
                  if (_isEditingTicket && _ticketErrors.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: TriplySpacing.xs),
                      child: Text(
                        'Check the highlighted fields',
                        textAlign: TextAlign.center,
                        style: TriplyType.caption.copyWith(
                          color: TriplyColors.fieldError,
                        ),
                      ),
                    ),
                  // A fade only, so it stays on with reduced motion; it also
                  // stops a double tap on "Done" from reaching "Save".
                  AnimatedSwitcher(
                    duration: TriplyMotion.standard,
                    transitionBuilder: guardedFadeTransition,
                    child: _isEditingTicket
                        ? _buildDoneButton()
                        : _buildSaveButton(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoneButton() {
    return SizedBox(
      key: const ValueKey('done'),
      width: double.infinity,
      child: PressScale(
        child: FilledButton.icon(
          onPressed: _finishTicketEditing,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Done editing'),
        ),
      ),
    );
  }

  Widget _buildSaveButton() {
    final enabled = !_savingTicket && !_ticketSaved;

    return SizedBox(
      key: const ValueKey('save'),
      width: double.infinity,
      child: PressScale(
        enabled: enabled,
        child: FilledButton.icon(
          onPressed: enabled ? _saveScannedTicket : null,
          icon: AnimatedSwitcher(
            duration: TriplyMotion.of(context, TriplyMotion.quick),
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: _savingTicket
                ? const SizedBox(
                    key: ValueKey('saving'),
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _ticketSaved
                        ? Icons.check_circle_outline
                        : Icons.save_outlined,
                    key: ValueKey(_ticketSaved),
                  ),
          ),
          label: Text(
            _savingTicket
                ? 'Saving ticket…'
                : _ticketSaved
                ? 'Ticket saved'
                : 'Save to My Trips',
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Camera states
// ---------------------------------------------------------------------------

/// Shown while the camera is starting up.
class _CameraStarting extends StatelessWidget {
  const _CameraStarting();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: TriplyColors.navy,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: TriplyColors.sky,
                  semanticsLabel: 'Starting camera',
                ),
              ),
              const SizedBox(height: TriplySpacing.md),
              Text(
                'Starting camera…',
                style: TriplyType.caption.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Permission-denied, unsupported-device and any other camera error.
///
/// The upload option, which works without a camera, sits right below.
class _CameraProblem extends StatelessWidget {
  const _CameraProblem({required this.error, required this.onRetry});

  final MobileScannerException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final code = error.errorCode;
    final denied = code == MobileScannerErrorCode.permissionDenied;
    final unsupported = code == MobileScannerErrorCode.unsupported;

    final IconData icon;
    final String title;
    final String message;

    if (denied) {
      icon = Icons.videocam_off_outlined;
      title = 'Camera access is off';
      message = 'Allow camera access in your device settings.';
    } else if (unsupported) {
      icon = Icons.no_photography_outlined;
      title = 'Camera not available';
      message = 'This device can’t scan with its camera.';
    } else {
      icon = Icons.error_outline_rounded;
      title = 'Camera unavailable';
      message = 'Something went wrong starting the camera.';
    }

    return ColoredBox(
      color: TriplyColors.navy,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TriplySpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
                child: Icon(icon, size: TriplyIconSize.lg, color: Colors.white),
              ),
              const SizedBox(height: TriplySpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TriplyType.title.copyWith(color: Colors.white),
              ),
              const SizedBox(height: TriplySpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TriplyType.bodySm.copyWith(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              if (!unsupported) ...[
                const SizedBox(height: TriplySpacing.md),
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, TriplySizes.minTapTarget),
                  ),
                  child: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Camera overlays
// ---------------------------------------------------------------------------

/// Dimmed surround, corner brackets, sweeping scan line and a short hint.
class _ScanGuide extends StatelessWidget {
  const _ScanGuide({required this.sweep});

  final Animation<double> sweep;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: CustomPaint(painter: _ScanFramePainter(sweep: sweep)),
        ),
        Positioned(
          left: TriplySpacing.md,
          right: TriplySpacing.md,
          bottom: TriplySpacing.md,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: TriplyColors.navy.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(TriplyRadii.chip),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TriplySpacing.md,
                  vertical: TriplySpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.center_focus_strong_outlined,
                      size: TriplyIconSize.sm,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Align the QR code or barcode',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TriplyType.caption.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  _ScanFramePainter({required this.sweep}) : super(repaint: sweep);

  final Animation<double> sweep;

  static const double _frameRadius = 18;
  static const double _bracketLength = 30;
  static const double _bracketStroke = 4;

  @override
  void paint(Canvas canvas, Size size) {
    // Narrower on a short camera, so the frame stays clear of the hint.
    final width = math.min(size.width * 0.72, (size.height - 120) / 0.8);
    if (width < 80) return;
    final height = width * 0.8;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.45),
      width: width,
      height: height,
    );
    final frame = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_frameRadius),
    );

    // Dim everything outside the frame so the code stands out.
    final scrim = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(frame),
    );
    canvas.drawPath(
      scrim,
      Paint()..color = TriplyColors.navy.withValues(alpha: 0.5),
    );

    // Scan line, clipped to the frame.
    canvas.save();
    canvas.clipRRect(frame);
    final t = Curves.easeInOut.transform(sweep.value);
    final y = rect.top + 14 + (rect.height - 28) * t;
    final lineRect = Rect.fromLTRB(
      rect.left + 16,
      y - 1.5,
      rect.right - 16,
      y + 1.5,
    );
    final gradient = LinearGradient(
      colors: [
        TriplyColors.sky.withValues(alpha: 0),
        TriplyColors.sky,
        TriplyColors.sky.withValues(alpha: 0),
      ],
    ).createShader(lineRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(lineRect.inflate(1), const Radius.circular(3)),
      Paint()
        ..shader = gradient
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(lineRect, const Radius.circular(1.5)),
      Paint()..shader = gradient,
    );
    canvas.restore();

    // Corner brackets.
    const r = _frameRadius;
    const len = _bracketLength;
    final l = rect.left;
    final t0 = rect.top;
    final rt = rect.right;
    final b = rect.bottom;
    final brackets = Path()
      ..moveTo(l, t0 + len)
      ..lineTo(l, t0 + r)
      ..arcToPoint(Offset(l + r, t0), radius: const Radius.circular(r))
      ..lineTo(l + len, t0)
      ..moveTo(rt - len, t0)
      ..lineTo(rt - r, t0)
      ..arcToPoint(Offset(rt, t0 + r), radius: const Radius.circular(r))
      ..lineTo(rt, t0 + len)
      ..moveTo(rt, b - len)
      ..lineTo(rt, b - r)
      ..arcToPoint(Offset(rt - r, b), radius: const Radius.circular(r))
      ..lineTo(rt - len, b)
      ..moveTo(l + len, b)
      ..lineTo(l + r, b)
      ..arcToPoint(Offset(l, b - r), radius: const Radius.circular(r))
      ..lineTo(l, b - len);
    canvas.drawPath(
      brackets,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = _bracketStroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ScanFramePainter oldDelegate) =>
      oldDelegate.sweep != sweep;
}

/// Covers the camera once a code or file has been captured.
class _CapturedOverlay extends StatelessWidget {
  const _CapturedOverlay({required this.isBarcode, this.onScanAgain});

  final bool isBarcode;
  final VoidCallback? onScanAgain;

  @override
  Widget build(BuildContext context) {
    const success = TriplyNoticePalette.success;

    return Material(
      color: TriplyColors.navy,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: TriplyMotion.of(context),
        curve: TriplyMotion.curve,
        builder: (context, t, child) => Opacity(opacity: t, child: child),
        child: Padding(
          padding: const EdgeInsets.only(
            left: TriplySpacing.md,
            right: TriplySpacing.xs,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
                child: Icon(Icons.check_rounded, color: success.icon),
              ),
              const SizedBox(width: TriplySpacing.sm),
              Expanded(
                child: Text(
                  isBarcode ? 'Code captured' : 'Ticket selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriplyType.title.copyWith(color: Colors.white),
                ),
              ),
              if (onScanAgain != null)
                PressScale(
                  child: IconButton(
                    onPressed: onScanAgain,
                    tooltip: 'Scan another ticket',
                    style: IconButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
