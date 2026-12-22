/// Decoding of the backend's ticket response, and the errors an upload can
/// end with. Plain Dart (no Flutter, no HTTP) so every case can be tested.
library;

import 'dart:convert';

enum TicketUploadErrorKind {
  /// The user cancelled, or left the screen.
  cancelled,
  timeout,
  network,
  unauthorized,
  tooLarge,
  unsupported,
  unreadable,
  server,
  invalidResponse,
  fileAccess,
}

/// A failed pick/upload/extraction with a message that is safe to show.
class TicketUploadException implements Exception {
  const TicketUploadException(this.kind, this.message);

  final TicketUploadErrorKind kind;
  final String message;

  /// Whether trying the same file again could succeed.
  bool get canRetry => switch (kind) {
    TicketUploadErrorKind.timeout ||
    TicketUploadErrorKind.network ||
    TicketUploadErrorKind.server ||
    TicketUploadErrorKind.fileAccess => true,
    _ => false,
  };

  @override
  String toString() => message;
}

/// A successful `/tickets/parse` response.
class ParsedTicketResponse {
  const ParsedTicketResponse({
    required this.ticket,
    required this.extractedText,
    this.extractionMethod,
    this.status,
    this.warnings = const [],
  });

  /// The backend's `ticket` object.
  final Map<String, dynamic> ticket;

  /// The raw text the backend read from the file (for diagnostics).
  final String extractedText;

  /// "text", "ocr" or "mixed".
  final String? extractionMethod;

  /// "parsed", "partial" or "no_ticket_found". Null when talking to an older
  /// backend that does not send it; the ticket is then treated as before.
  final String? status;

  /// Machine-readable parser warnings. Never shown verbatim; diagnostics only.
  final List<String> warnings;

  /// The parser found no journey; [ticket] is then empty and must not be
  /// turned into a draft.
  bool get foundNoTicket => status == 'no_ticket_found';

  /// Some journey fields could not be read and need the user's review.
  bool get isPartial => status == 'partial';
}

/// Turns an HTTP status and body into a [ParsedTicketResponse], or throws a
/// [TicketUploadException] with a useful message.
ParsedTicketResponse parseTicketResponse(int statusCode, String body) {
  Object? decoded;
  var isJson = true;
  try {
    decoded = body.trim().isEmpty ? null : jsonDecode(body);
  } on FormatException {
    isJson = false;
  }

  if (statusCode != 200) {
    throw _errorForStatus(statusCode, isJson ? decoded : null);
  }

  if (!isJson || decoded is! Map) {
    throw const TicketUploadException(
      TicketUploadErrorKind.invalidResponse,
      'The server sent a reply the app could not read. '
      'Please try again in a moment.',
    );
  }

  final status = decoded['status'];
  final noTicket = status == 'no_ticket_found';

  // Normal (parsed / partial / older-backend) responses must carry a ticket
  // object. A "no ticket found" response may send null, {} or an all-null
  // object: there is nothing to review, so it is normalised to an empty map.
  final ticket = decoded['ticket'];
  if (noTicket
      ? (ticket != null && ticket is! Map)
      : (ticket is! Map || ticket.isEmpty)) {
    throw const TicketUploadException(
      TicketUploadErrorKind.invalidResponse,
      'The server did not return any ticket details. Please try again.',
    );
  }

  final text = decoded['extracted_text'];
  final method = decoded['extraction_method'];
  final warnings = decoded['warnings'];
  return ParsedTicketResponse(
    ticket: ticket is Map ? Map<String, dynamic>.from(ticket) : const {},
    extractedText: text is String ? text : '',
    extractionMethod: method is String ? method : null,
    status: status is String ? status : null,
    warnings: warnings is List ? warnings.whereType<String>().toList() : const [],
  );
}

/// FastAPI sends `detail` as a string, or a list of `{msg: ...}` for
/// validation errors.
String? _detail(Object? decoded) {
  if (decoded is! Map) return null;
  final detail = decoded['detail'];
  if (detail is String && detail.trim().isNotEmpty) return detail.trim();
  if (detail is List) {
    final messages = detail
        .whereType<Map>()
        .map((item) => item['msg'])
        .whereType<String>()
        .toList();
    if (messages.isNotEmpty) return messages.join(' ');
  }
  return null;
}

TicketUploadException _errorForStatus(int status, Object? decoded) {
  final detail = _detail(decoded);

  if (status == 401 || status == 403) {
    return const TicketUploadException(
      TicketUploadErrorKind.unauthorized,
      'Your session has expired. Please sign out and sign in again.',
    );
  }
  if (status == 413) {
    return TicketUploadException(
      TicketUploadErrorKind.tooLarge,
      detail ?? 'That file is too large. The limit is 15 MB.',
    );
  }
  if (status == 400 || status == 415) {
    return TicketUploadException(
      TicketUploadErrorKind.unsupported,
      detail ?? 'That file type is not supported. Use a PDF, JPG or PNG.',
    );
  }
  if (status == 422) {
    return TicketUploadException(
      TicketUploadErrorKind.unreadable,
      detail ?? 'The ticket could not be read from this file.',
    );
  }
  if (status == 404) {
    return const TicketUploadException(
      TicketUploadErrorKind.server,
      'The ticket service was not found. Make sure the app and the '
      'backend are the same version.',
    );
  }
  if (status == 503 && detail != null) {
    return TicketUploadException(TicketUploadErrorKind.server, detail);
  }
  return TicketUploadException(
    TicketUploadErrorKind.server,
    'The Triply server had a problem (error $status). '
    'Please try again in a moment.',
  );
}
