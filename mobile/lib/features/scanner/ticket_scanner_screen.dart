import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:android_file_picker/android_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/common/triply_buttons.dart';
import '../../core/common/triply_feedback.dart';
import '../../core/theme/triply_tokens.dart';
import 'ticket_models.dart';
import 'ticket_response.dart';
import 'ticket_review_form.dart';
import 'ticket_upload_service.dart';

/// Radius shared by the camera preview and the result card.
const double _kSurfaceRadius = 20;

/// Largest ticket file accepted. Matches the backend limit, so a too-large
/// file is refused on the phone instead of after a slow upload.
const int _kMaxUploadBytes = 15 * 1024 * 1024;

const List<String> _kAllowedExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

/// Where an uploaded ticket is in its journey. Each stage has its own
/// message, so the screen never says "Opening files…" while it is really
/// uploading or reading the ticket.
enum _Stage { idle, picking, reading, uploading, analysing }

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
  String? _result;
  String? _fileName;
  bool _isBarcode = false;

  // Upload flow.
  _Stage _stage = _Stage.idle;
  double? _progress;
  TicketUploadException? _uploadError;
  PlatformFile? _pickedFile;
  Uint8List? _ticketBytes;
  TicketUploadService? _uploadService;

  // Review flow.
  TicketDraft? _draft;
  int _draftId = 0;
  Map<String, String> _errors = {};
  bool _isSaving = false;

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
          const TicketUploadException(
            TicketUploadErrorKind.fileAccess,
            'Android closed Triply while you were choosing a file, and the '
            'file could not be recovered. Please choose it again.',
          ),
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
    if (_isBusy || _isSaving) return;

    setState(() {
      _stage = _Stage.picking;
      _uploadError = null;
      _progress = null;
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
        TicketUploadException(
          TicketUploadErrorKind.fileAccess,
          error.code == 'already_active'
              ? 'The file picker is already open. Close it and try again.'
              : 'Could not open the file picker. Please try again.',
        ),
      );
      return;
    } catch (_) {
      if (!mounted) return;
      _showUploadError(
        const TicketUploadException(
          TicketUploadErrorKind.fileAccess,
          'Could not open the file picker. Please try again.',
        ),
      );
      return;
    }

    if (!mounted) return;
    if (picked == null) {
      // The user backed out of the picker. That is not an error.
      setState(() => _stage = _Stage.idle);
      return;
    }
    await _processFile(picked);
  }

  /// Checks, reads and uploads [picked], then shows the review form.
  Future<void> _processFile(PlatformFile picked) async {
    final service = TicketUploadService();
    _uploadService = service;
    _pickedFile = picked;

    try {
      setState(() {
        _stage = _Stage.reading;
        _uploadError = null;
        _progress = null;
        _fileName = picked.name;
      });

      final extension = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : '';
      if (!_kAllowedExtensions.contains(extension)) {
        throw const TicketUploadException(
          TicketUploadErrorKind.unsupported,
          'Please choose a PDF, JPG, JPEG or PNG file.',
        );
      }

      final Uint8List bytes;
      try {
        final size = await picked.length();
        if (size == null) {
          throw const TicketUploadException(
            TicketUploadErrorKind.unreadable,
            'Could not determine the file size. Please choose another file.',
          );
        }
        if (size == 0) {
          throw const TicketUploadException(
            TicketUploadErrorKind.unreadable,
            'That file is empty. Please choose another one.',
          );
        }
        if (size > _kMaxUploadBytes) {
          throw const TicketUploadException(
            TicketUploadErrorKind.tooLarge,
            'That file is larger than 15 MB. Please choose a smaller one.',
          );
        }
        bytes = await picked.readAsBytes().timeout(const Duration(seconds: 30));
      } on TicketUploadException {
        rethrow;
      } on TimeoutException {
        throw const TicketUploadException(
          TicketUploadErrorKind.fileAccess,
          'Reading the file took too long. If it is stored in the cloud '
          '(for example Google Drive), download it first and try again.',
        );
      } catch (_) {
        throw const TicketUploadException(
          TicketUploadErrorKind.fileAccess,
          'Could not read that file. Please choose it again.',
        );
      }

      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        throw const TicketUploadException(
          TicketUploadErrorKind.unauthorized,
          'Your session has expired. Please sign in again.',
        );
      }

      if (!mounted) return;
      setState(() {
        _stage = _Stage.uploading;
        _progress = 0;
      });

      final response = await service.parse(
        bytes: bytes,
        fileName: picked.name,
        accessToken: session.accessToken,
        onProgress: (value) {
          if (!mounted || _stage == _Stage.idle) return;
          setState(() {
            if (value >= 1) {
              _stage = _Stage.analysing;
              _progress = null;
            } else {
              _progress = value;
            }
          });
        },
      );

      if (!mounted) return;
      if (kDebugMode) {
        debugPrint(
          'Ticket parsed via ${response.extractionMethod ?? 'unknown'} '
          '(${response.extractedText.length} characters) from $kTriplyApiBaseUrl',
        );
      }

      // Nothing was found: do not build a draft from an empty ticket.
      if (response.foundNoTicket) {
        _showUploadError(
          const TicketUploadException(
            TicketUploadErrorKind.unreadable,
            'No ticket details could be read from this file. '
            'Try a clearer copy, or enter the trip details manually.',
          ),
        );
        return;
      }

      _sweep.stop();
      setState(() {
        _hasResult = true;
        _isBarcode = false;
        _result = null;
        _fileName = picked.name;
        _ticketBytes = bytes;
        _draft = TicketDraft.fromApi(response.ticket);
        _draftId++;
        _errors = {};
        _stage = _Stage.idle;
        _progress = null;
        _pickedFile = null;
      });
    } on TicketUploadException catch (error) {
      if (!mounted) return;
      if (error.kind == TicketUploadErrorKind.cancelled) {
        setState(() {
          _stage = _Stage.idle;
          _progress = null;
        });
        return;
      }
      _showUploadError(error);
    } catch (error) {
      if (kDebugMode) debugPrint('Unexpected upload error: $error');
      if (!mounted) return;
      _showUploadError(
        const TicketUploadException(
          TicketUploadErrorKind.server,
          'Something went wrong while reading your ticket. Please try again.',
        ),
      );
    } finally {
      if (identical(_uploadService, service)) _uploadService = null;
    }
  }

  void _showUploadError(TicketUploadException error) {
    setState(() {
      _stage = _Stage.idle;
      _progress = null;
      _uploadError = error;
      // A retry can reuse the same file only when it was readable at all.
      if (!error.canRetry) _pickedFile = null;
    });
  }

  void _cancelUpload() {
    _uploadService?.cancel();
    if (_stage == _Stage.picking) return;
    setState(() {
      _stage = _Stage.idle;
      _progress = null;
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

  // ---- Saving ----------------------------------------------------------

  void _clearError(String key) {
    if (_errors.containsKey(key)) {
      setState(() => _errors = Map.of(_errors)..remove(key));
    }
  }

  Future<void> _saveTrip() async {
    final draft = _draft;
    if (_isSaving || draft == null) return;

    final errors = draft.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      context.feedback.error(
        errors.values.first,
        title: 'Check your trip details',
      );
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      context.feedback.error('Please sign in again.', title: 'Session expired');
      return;
    }

    final ticketBytes = _ticketBytes;
    final originalName = _fileName;

    setState(() {
      _isSaving = true;
      _errors = {};
    });

    String? insertedTripId;
    String? uploadedPath;

    try {
      var existing = client.from('trips').select('user_id');
      for (final entry in draft.duplicateFilter(user.id).entries) {
        existing = existing.eq(entry.key, entry.value);
      }
      final duplicates = await existing
          .limit(1)
          .timeout(const Duration(seconds: 20));

      if (duplicates.isNotEmpty) {
        if (!mounted) return;
        context.feedback.warning(
          'You have already saved a trip from ${draft.values['origin']} to '
          '${draft.values['destination']} at this time.',
          title: 'Trip already saved',
        );
        return;
      }

      final inserted = await client
          .from('trips')
          .insert(draft.toTripRow(userId: user.id, now: DateTime.now()))
          .select('id')
          .single()
          .timeout(const Duration(seconds: 20));

      insertedTripId = inserted['id'].toString();

      if (ticketBytes != null && originalName != null) {
        final extension = originalName.contains('.')
            ? originalName.split('.').last.toLowerCase()
            : '';

        final contentType = switch (extension) {
          'pdf' => 'application/pdf',
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          _ => throw StateError('Unsupported ticket attachment type.'),
        };

        final storagePath = '${user.id}/$insertedTripId/original.$extension';

        await client.storage
            .from('trip-tickets')
            .uploadBinary(
              storagePath,
              ticketBytes,
              fileOptions: FileOptions(contentType: contentType, upsert: false),
            )
            .timeout(const Duration(seconds: 60));

        uploadedPath = storagePath;

        await client
            .from('trips')
            .update({
              'ticket_file_path': storagePath,
              'ticket_file_name': originalName,
              'ticket_file_type': contentType,
            })
            .eq('id', insertedTripId)
            .eq('user_id', user.id)
            .timeout(const Duration(seconds: 20));
      }

      if (!mounted) return;
      context.feedback.success(
        ticketBytes == null
            ? 'Your trip has been saved.'
            : 'Your trip and original ticket have been saved.',
        title: 'Trip added',
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (insertedTripId != null) {
        try {
          if (uploadedPath != null) {
            await client.storage.from('trip-tickets').remove([uploadedPath]);
          }
          await client
              .from('trips')
              .delete()
              .eq('id', insertedTripId)
              .eq('user_id', user.id);
        } catch (cleanupError) {
          debugPrint('Ticket save cleanup failed: $cleanupError');
        }
      }

      if (!mounted) return;
      context.feedback.error(_saveErrorMessage(error), title: 'Trip not saved');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _saveErrorMessage(Object error) {
    if (error is TimeoutException || error is SocketException) {
      return 'No connection. Your details are kept, so you can try again '
          'when you are back online.';
    }
    if (error is PostgrestException) {
      final message = error.message.toLowerCase();
      if (message.contains('row-level security') ||
          message.contains('jwt') ||
          message.contains('permission denied')) {
        return 'Your account was not allowed to save this trip. Please sign '
            'out and sign in again, then retry. Your details are kept.';
      }
      if (message.contains('duplicate key')) {
        return 'This trip is already saved.';
      }
      return 'The trip could not be saved (${error.message}). '
          'Your details are kept.';
    }
    return 'The trip could not be saved. Your details are kept, so please '
        'try again.';
  }

  void _scanAgain() {
    _uploadService?.cancel();
    _sweep.repeat(reverse: true);
    setState(() {
      _hasResult = false;
      _result = null;
      _fileName = null;
      _isBarcode = false;
      _draft = null;
      _errors = {};
      _stage = _Stage.idle;
      _uploadError = null;
      _pickedFile = null;
      _ticketBytes = null;
      _progress = null;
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
    _uploadService?.cancel();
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
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                    children: [...previous, ?current],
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
    final error = _uploadError;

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
        if (_stage == _Stage.reading ||
            _stage == _Stage.uploading ||
            _stage == _Stage.analysing)
          _buildProgress()
        else ...[
          if (error != null) ...[
            _buildUploadError(error),
            const SizedBox(height: TriplySpacing.md),
          ],
          OutlinedButton.icon(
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
        ],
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
                'Supported formats: PDF, JPG, JPEG and PNG (up to 15 MB)',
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

  Widget _buildProgress() {
    final (title, detail) = switch (_stage) {
      _Stage.reading => ('Reading your file…', 'Getting it ready to upload.'),
      _Stage.uploading => (
        'Uploading your ticket…',
        _progress == null ? '' : '${(_progress! * 100).round()}%',
      ),
      _ => (
        'Reading your ticket…',
        'Finding the trip details. Scanned tickets can take a little longer.',
      ),
    };
    const info = TriplyNoticePalette.info;

    return Container(
      padding: const EdgeInsets.all(TriplySpacing.md),
      decoration: BoxDecoration(
        color: TriplyColors.surface,
        borderRadius: BorderRadius.circular(TriplyRadii.control + 4),
        border: Border.all(color: TriplyColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: info.iconBackground,
                ),
                child: Icon(
                  Icons.upload_file_rounded,
                  size: TriplyIconSize.md,
                  color: info.icon,
                ),
              ),
              const SizedBox(width: TriplySpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TriplyType.body.copyWith(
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
              if (detail.isNotEmpty && _stage == _Stage.uploading)
                Text(
                  detail,
                  style: TriplyType.bodySm.copyWith(color: TriplyColors.navy),
                ),
            ],
          ),
          const SizedBox(height: TriplySpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(TriplyRadii.chip),
            child: LinearProgressIndicator(
              value: _stage == _Stage.uploading ? _progress : null,
              minHeight: 6,
              color: TriplyColors.skyDeep,
              backgroundColor: TriplyColors.skyTint,
              semanticsLabel: title,
            ),
          ),
          if (_stage == _Stage.analysing) ...[
            const SizedBox(height: TriplySpacing.xs),
            Text(detail, style: TriplyType.caption),
          ],
          const SizedBox(height: TriplySpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _cancelUpload,
              child: const Text('Cancel'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadError(TicketUploadException error) {
    const palette = TriplyNoticePalette.error;

    return Container(
      padding: const EdgeInsets.all(TriplySpacing.md),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(TriplyRadii.control + 4),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
                      'We couldn’t read your ticket',
                      style: TriplyType.body.copyWith(
                        color: palette.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      error.message,
                      style: TriplyType.bodySm.copyWith(color: palette.text),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (error.canRetry && _pickedFile != null) ...[
            const SizedBox(height: TriplySpacing.xs),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _retryUpload,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResult() {
    const success = TriplyNoticePalette.success;
    final name = _fileName ?? '';
    final isPdf = name.toLowerCase().endsWith('.pdf');
    final draft = _draft;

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
                              : isPdf
                              ? 'Extracted from your PDF'
                              : 'Extracted from your image',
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
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TriplyType.bodySm.copyWith(
                                color: TriplyColors.skyDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: TriplySpacing.sm + 2),
              if (draft != null) ...[
                const Divider(height: TriplySpacing.lg),
                Text(
                  'Review your trip details',
                  style: TriplyType.title.copyWith(color: TriplyColors.navy),
                ),
                const SizedBox(height: TriplySpacing.xs),
                Text(
                  'Tap any field to correct it. Only what is saved with your '
                  'trip is shown here.',
                  style: TriplyType.caption.copyWith(
                    color: TriplyColors.inkMuted,
                  ),
                ),
                const SizedBox(height: TriplySpacing.md),
                TicketReviewForm(
                  key: ValueKey('review-$_draftId'),
                  draft: draft,
                  errors: _errors,
                  onEdited: _clearError,
                ),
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
        if (draft != null) ...[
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
