import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/common/triply_buttons.dart';
import '../../core/common/triply_feedback.dart';
import '../../core/theme/triply_tokens.dart';

/// Radius shared by the camera preview and the result card.
const double _kSurfaceRadius = 20;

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
  bool _isPickingFile = false;
  String? _result;
  String? _fileName;
  bool _isBarcode = false;
  Map<String, dynamic>? _ticketDetails;
  final Map<String, TextEditingController> _fieldControllers = {};
  bool _isSaving = false;

  String _field(String key) => _fieldControllers[key]?.text.trim() ?? '';

  void _prepareReview(Map<String, dynamic> ticket) {
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    _fieldControllers.clear();

    for (final key in [
      'origin',
      'destination',
      'departure',
      'transport_type',
      'operator',
      'service_number',
      'passenger',
      'booking_reference',
      'seat',
      'coach',
      'origin_code',
      'destination_code',
      'boarding_point',
      'dropping_point',
    ]) {
      _fieldControllers[key] = TextEditingController(
        text: ticket[key]?.toString() ?? '',
      );
    }
  }

  Future<void> _saveTrip() async {
    if (_isSaving || _ticketDetails == null) return;

    final origin = _field('origin');
    final destination = _field('destination');
    final departureText = _field('departure');

    if (origin.isEmpty || destination.isEmpty || departureText.isEmpty) {
      context.feedback.error(
        'Please enter the origin, destination and departure date.',
        title: 'Missing trip details',
      );
      return;
    }

    final departure = DateTime.tryParse(departureText);
    if (departure == null) {
      context.feedback.error(
        'Enter a valid departure date and time in ISO format.',
        title: 'Invalid departure',
      );
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      context.feedback.error('Please sign in again.', title: 'Session expired');
      return;
    }

    final rawTransport = _field('transport_type').toLowerCase();
    final transport = ['flight', 'train', 'bus'].contains(rawTransport)
        ? rawTransport
        : 'other';

    setState(() => _isSaving = true);

    try {
      await Supabase.instance.client.from('trips').insert({
        'user_id': user.id,
        'transport': transport,
        'origin': origin,
        'destination': destination,
        'from_code': _field('origin_code').isEmpty
            ? null
            : _field('origin_code'),
        'to_code': _field('destination_code').isEmpty
            ? null
            : _field('destination_code'),
        'departure': departure.toIso8601String(),
        'carrier': _field('operator').isEmpty ? null : _field('operator'),
        'service_number': _field('service_number').isEmpty
            ? null
            : _field('service_number'),
        'passenger': _field('passenger').isEmpty ? null : _field('passenger'),
        'booking_reference': _field('booking_reference').isEmpty
            ? null
            : _field('booking_reference'),
        'seat': _field('seat').isEmpty ? null : _field('seat'),
        'coach': _field('coach').isEmpty ? null : _field('coach'),
        'boarding_point': _field('boarding_point').isEmpty
            ? null
            : _field('boarding_point'),
        'dropping_point': _field('dropping_point').isEmpty
            ? null
            : _field('dropping_point'),
        'status': departure.isAfter(DateTime.now()) ? 'upcoming' : 'completed',
      });

      if (!mounted) return;
      context.feedback.success(
        'Your trip has been saved.',
        title: 'Trip added',
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      context.feedback.error(
        error.toString().replaceFirst('Exception: ', ''),
        title: 'Could not save trip',
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _sweep.repeat(reverse: true);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasResult) return;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;

      if (value != null && value.trim().isNotEmpty) {
        _sweep.stop();
        setState(() {
          _hasResult = true;
          _isBarcode = true;
          _result = value.trim();
          _fileName = null;
        });
        return;
      }
    }
  }

  Future<void> _pickTicket() async {
    if (_isPickingFile) return;

    setState(() => _isPickingFile = true);

    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );

      if (!mounted || files.isEmpty) return;

      final picked = files.first;

      if (!picked.name.toLowerCase().endsWith('.pdf')) {
        context.feedback.error(
          'Image ticket extraction is not available yet. Please select a PDF.',
          title: 'Unsupported format',
        );
        return;
      }

      final filePath = picked.path;
      if (filePath == null) {
        throw Exception('Could not read the selected PDF.');
      }

      final bytes = await File(filePath).readAsBytes();
      final session = Supabase.instance.client.auth.currentSession;

      if (session == null) {
        throw Exception('Please sign in again before uploading a ticket.');
      }

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('http://172.16.199.116:8001/tickets/parse/pdf'),
      );

      request.headers['Authorization'] = 'Bearer ${session.accessToken}';
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: picked.name),
      );

      final response = await request.send().timeout(
        const Duration(seconds: 60),
      );

      final responseBody = await response.stream.bytesToString();
      final decoded = jsonDecode(responseBody);
      debugPrint('TRIPLY PARSED TICKET: ${decoded["ticket"]}');

      if (response.statusCode != 200) {
        final message = decoded is Map
            ? (decoded['detail'] ?? 'Could not extract ticket details.')
            : 'Could not extract ticket details.';
        throw Exception(message);
      }

      if (decoded is! Map) {
        throw Exception('The server returned an invalid response.');
      }

      final rawTicket = decoded['ticket'] ?? decoded['data'] ?? decoded;

      if (rawTicket is! Map) {
        throw Exception('No ticket details were returned.');
      }

      if (!mounted) return;

      _sweep.stop();
      final ticket = Map<String, dynamic>.from(rawTicket);
      _prepareReview(ticket);

      setState(() {
        _hasResult = true;
        _isBarcode = false;
        _result = null;
        _fileName = picked.name;
        _ticketDetails = ticket;
      });
    } catch (error) {
      if (!mounted) return;

      final message = error is http.ClientException || error is TimeoutException
          ? 'Could not reach the Triply server. Check that it is running and your phone is on the same Wi-Fi.'
          : error.toString().replaceFirst('Exception: ', '');

      context.feedback.error(message, title: 'Upload failed');
    } finally {
      if (mounted) {
        setState(() => _isPickingFile = false);
      }
    }
  }

  void _scanAgain() {
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    _fieldControllers.clear();
    _sweep.repeat(reverse: true);
    setState(() {
      _hasResult = false;
      _result = null;
      _fileName = null;
      _isBarcode = false;
      _ticketDetails = null;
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
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    _fieldControllers.clear();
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
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: TriplySpacing.maxContentWidth + 2 * TriplySpacing.lg,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                TriplySpacing.lg,
                TriplySpacing.xs,
                TriplySpacing.lg,
                TriplySpacing.lg,
              ),
              children: [
                Text(
                  'Scan your ticket',
                  style: TriplyType.headline.copyWith(color: TriplyColors.navy),
                ),
                const SizedBox(height: TriplySpacing.xs),
                Text(
                  'Point your camera at the QR code or barcode on your ticket.',
                  style: TriplyType.bodySm.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
                const SizedBox(height: TriplySpacing.md + TriplySpacing.xs),
                _buildCamera(),
                const SizedBox(height: TriplySpacing.lg),
                AnimatedSwitcher(
                  duration: TriplyMotion.of(context, TriplyMotion.quick),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, if (current != null) current],
                  ),
                  child: _hasResult ? _buildResult() : _buildUpload(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- Camera ---------------------------------------------------------

  Widget _buildCamera() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: TriplyColors.navy,
        borderRadius: BorderRadius.circular(_kSurfaceRadius),
        boxShadow: TriplyShadows.card,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_kSurfaceRadius),
        child: AspectRatio(
          aspectRatio: 0.92,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: _cameraController,
                fit: BoxFit.cover,
                onDetect: _onDetect,
                placeholderBuilder: (context) => const _CameraStarting(),
                errorBuilder: (context, error) =>
                    _CameraProblem(error: error, onRetry: _retryCamera),
              ),
              // Guidance is only drawn while the camera is actually live,
              // so it never sits on top of the loading or error states.
              if (!_hasResult)
                ValueListenableBuilder<MobileScannerState>(
                  valueListenable: _cameraController,
                  builder: (context, state, _) {
                    if (!state.isRunning) return const SizedBox.shrink();
                    return _ScanGuide(
                      sweep: TriplyMotion.reduced(context)
                          ? const AlwaysStoppedAnimation<double>(0.5)
                          : _sweep,
                    );
                  },
                ),
              if (_hasResult) _CapturedOverlay(isBarcode: _isBarcode),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Below the camera -----------------------------------------------

  Widget _buildUpload() {
    return Column(
      key: const ValueKey('upload'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: TriplySpacing.md),
              child: Text(
                'OR',
                style: TriplyType.caption.copyWith(
                  color: TriplyColors.inkFaint,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: TriplySpacing.md),
        OutlinedButton.icon(
          onPressed: _isPickingFile ? null : _pickTicket,
          icon: _isPickingFile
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
            _isPickingFile ? 'Opening files…' : 'Upload PDF or image',
          ),
        ),
        const SizedBox(height: TriplySpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: TriplyColors.inkFaint,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Supported formats: PDF, JPG, JPEG and PNG',
                textAlign: TextAlign.center,
                style: TriplyType.caption.copyWith(
                  color: TriplyColors.inkFaint,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildResult() {
    const success = TriplyNoticePalette.success;
    final name = _fileName ?? '';
    final isPdf = name.toLowerCase().endsWith('.pdf');

    return Column(
      key: const ValueKey('result'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(TriplySpacing.md + 2),
          decoration: BoxDecoration(
            color: TriplyColors.surface,
            borderRadius: BorderRadius.circular(_kSurfaceRadius),
            border: Border.all(color: TriplyColors.divider),
            boxShadow: TriplyShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: success.iconBackground,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: TriplyIconSize.md,
                      color: success.icon,
                    ),
                  ),
                  const SizedBox(width: TriplySpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isBarcode
                              ? 'Code detected'
                              : 'Ticket details extracted',
                          style: TriplyType.title.copyWith(
                            color: TriplyColors.navy,
                          ),
                        ),
                        Text(
                          _isBarcode
                              ? 'Scanned with your camera'
                              : 'Extracted from your PDF',
                          style: TriplyType.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TriplySpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: TriplySpacing.sm + 2,
                  vertical: TriplySpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: TriplyColors.canvas,
                  borderRadius: BorderRadius.circular(TriplyRadii.control - 4),
                ),
                child: _isBarcode
                    ? SelectableText(
                        _result ?? '',
                        style: TriplyType.bodySm.copyWith(
                          color: TriplyColors.skyDeep,
                        ),
                      )
                    : Row(
                        children: [
                          Icon(
                            isPdf
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined,
                            size: TriplyIconSize.md,
                            color: TriplyColors.skyDeep,
                          ),
                          const SizedBox(width: TriplySpacing.xs),
                          Expanded(
                            child: SelectableText(
                              name,
                              style: TriplyType.bodySm.copyWith(
                                color: TriplyColors.skyDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: TriplySpacing.sm + 2),
              if (_ticketDetails != null) ...[
                const Divider(height: TriplySpacing.lg),
                Text(
                  'Review your trip details',
                  style: TriplyType.title.copyWith(color: TriplyColors.navy),
                ),
                const SizedBox(height: TriplySpacing.xs),
                Text(
                  'Check the extracted information and correct anything that is missing.',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
                const SizedBox(height: TriplySpacing.md),
                ...[
                  ('origin', 'Origin'),
                  ('destination', 'Destination'),
                  ('departure', 'Departure (ISO date/time)'),
                  ('transport_type', 'Transport (flight/train/bus)'),
                  ('operator', 'Carrier / Operator'),
                  ('service_number', 'Service Number'),
                  ('passenger', 'Passenger'),
                  ('booking_reference', 'Booking Reference'),
                  ('seat', 'Seat'),
                  ('coach', 'Coach'),
                  ('origin_code', 'Origin Code'),
                  ('destination_code', 'Destination Code'),
                  ('boarding_point', 'Boarding Point'),
                  ('dropping_point', 'Dropping Point'),
                ].map((field) {
                  final key = field.$1;
                  final label = field.$2;
                  final controller = _fieldControllers[key]!;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
                    child: TextField(
                      controller: controller,
                      style: TriplyType.bodySm.copyWith(
                        color: TriplyColors.navy,
                      ),
                      decoration: InputDecoration(
                        labelText: label,
                        isDense: true,
                      ),
                    ),
                  );
                }),
              ] else if (_isBarcode)
                Text(
                  'Barcode detected successfully.',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: TriplySpacing.md),
        if (_ticketDetails != null) ...[
          TriplyPrimaryButton(
            label: 'Save trip',
            loading: _isSaving,
            onPressed: _isSaving ? null : _saveTrip,
          ),
          const SizedBox(height: TriplySpacing.sm),
        ],
        OutlinedButton(
          onPressed: _isSaving ? null : _scanAgain,
          child: const Text('Scan another ticket'),
        ),
      ],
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
    );
  }
}

/// Permission-denied, unsupported-device and any other camera error.
///
/// Always points the user at the upload option, which works without a camera.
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
      message =
          'Allow camera access in your device settings to scan tickets, '
          'or upload your ticket below.';
    } else if (unsupported) {
      icon = Icons.no_photography_outlined;
      title = 'Camera not available';
      message =
          'This device can’t scan with its camera. '
          'You can still upload your ticket below.';
    } else {
      icon = Icons.error_outline_rounded;
      title = 'Camera unavailable';
      message =
          'Something went wrong starting the camera. '
          'Try again, or upload your ticket below.';
    }

    return ColoredBox(
      color: TriplyColors.navy,
      child: Center(
        child: Padding(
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
                        'Align the code inside the frame',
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
    final width = size.width * 0.72;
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
  const _CapturedOverlay({required this.isBarcode});

  final bool isBarcode;

  @override
  Widget build(BuildContext context) {
    const success = TriplyNoticePalette.success;

    return ColoredBox(
      color: TriplyColors.navy.withValues(alpha: 0.78),
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: TriplyMotion.of(context),
          curve: TriplyMotion.curve,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.scale(scale: 0.88 + 0.12 * t, child: child),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
                child: Icon(Icons.check_rounded, size: 40, color: success.icon),
              ),
              const SizedBox(height: TriplySpacing.sm),
              Text(
                isBarcode ? 'Code captured' : 'Ticket selected',
                style: TriplyType.title.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
