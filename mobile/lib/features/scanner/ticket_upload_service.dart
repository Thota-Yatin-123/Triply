import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'ticket_response.dart';

/// Address of the Triply backend.
///
/// Override per build with
/// `flutter run --dart-define=TRIPLY_API_URL=http://<computer-ip>:8001`.
/// The default is the address the app used before this was configurable.
const String kTriplyApiBaseUrl = String.fromEnvironment(
  'TRIPLY_API_URL',
  defaultValue: 'http://172.16.199.116:8001',
);

/// Longest the upload plus the server's reading (including OCR) may take.
const Duration _kTotalTimeout = Duration(seconds: 120);

/// Longest to wait for a TCP connection to the server.
const Duration _kConnectTimeout = Duration(seconds: 10);

const int _kChunkSize = 64 * 1024;

/// Uploads one ticket file to the backend and returns what it found.
///
/// One instance handles one upload at a time. [cancel] aborts the request in
/// flight; the pending [parse] then throws a
/// [TicketUploadErrorKind.cancelled] exception.
class TicketUploadService {
  TicketUploadService({String? baseUrl})
    : baseUrl = baseUrl ?? kTriplyApiBaseUrl;

  final String baseUrl;

  http.Client? _client;
  bool _cancelled = false;

  /// Aborts the upload that is running, if any.
  void cancel() {
    _cancelled = true;
    _client?.close();
  }

  /// Sends [bytes] to `/tickets/parse`.
  ///
  /// [onProgress] reports the share of the file sent so far (0 to 1). After
  /// it reaches 1 the server is reading the file, which can take a while for
  /// scanned tickets.
  Future<ParsedTicketResponse> parse({
    required Uint8List bytes,
    required String fileName,
    required String accessToken,
    void Function(double progress)? onProgress,
  }) async {
    _cancelled = false;
    final client = IOClient(HttpClient()..connectionTimeout = _kConnectTimeout);
    _client = client;

    try {
      return await _send(
        client,
        bytes,
        fileName,
        accessToken,
        onProgress,
      ).timeout(_kTotalTimeout);
    } on TicketUploadException {
      rethrow;
    } catch (error) {
      if (_cancelled) {
        throw const TicketUploadException(
          TicketUploadErrorKind.cancelled,
          'Upload cancelled.',
        );
      }
      throw _describe(error);
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  Future<ParsedTicketResponse> _send(
    http.Client client,
    Uint8List bytes,
    String fileName,
    String accessToken,
    void Function(double progress)? onProgress,
  ) async {
    final request =
        http.MultipartRequest('POST', Uri.parse('$baseUrl/tickets/parse'))
          ..headers['Authorization'] = 'Bearer $accessToken'
          ..headers['Accept'] = 'application/json';

    // Streamed in chunks so progress follows what is actually sent. The
    // content type is left out on purpose: the backend reads the real type
    // from the file's bytes.
    request.files.add(
      http.MultipartFile(
        'file',
        _chunks(bytes, onProgress),
        bytes.length,
        filename: fileName,
      ),
    );

    final response = await client.send(request);
    final body = await response.stream.bytesToString();
    return parseTicketResponse(response.statusCode, body);
  }

  static Stream<List<int>> _chunks(
    Uint8List bytes,
    void Function(double progress)? onProgress,
  ) async* {
    for (var start = 0; start < bytes.length; start += _kChunkSize) {
      final end = math.min(start + _kChunkSize, bytes.length);
      yield Uint8List.sublistView(bytes, start, end);
      onProgress?.call(end / bytes.length);
    }
  }

  static TicketUploadException _describe(Object error) {
    if (error is TimeoutException) {
      return const TicketUploadException(
        TicketUploadErrorKind.timeout,
        'The server took too long to answer. Check your connection and '
        'try again.',
      );
    }
    if (error is SocketException ||
        error is http.ClientException ||
        error is HttpException ||
        error is TlsException) {
      return const TicketUploadException(
        TicketUploadErrorKind.network,
        'Could not reach the Triply server. Check your internet '
        'connection and try again.',
      );
    }
    if (error is FormatException) {
      return const TicketUploadException(
        TicketUploadErrorKind.server,
        'The server address is not valid.',
      );
    }
    return const TicketUploadException(
      TicketUploadErrorKind.server,
      'Something went wrong while sending your ticket. Please try again.',
    );
  }
}
