import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:triply/features/scanner/ticket_response.dart';

TicketUploadException failure(int status, String body) {
  try {
    parseTicketResponse(status, body);
  } on TicketUploadException catch (error) {
    return error;
  }
  throw StateError('Expected a TicketUploadException');
}

void main() {
  group('successful responses', () {
    test('decodes ticket, text and method', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'status': 'parsed',
          'extraction_method': 'ocr',
          'extracted_text': 'AIR INDIA',
          'ticket': {'transport_type': 'flight', 'passenger': null},
        }),
      );

      expect(result.ticket['transport_type'], 'flight');
      expect(result.ticket['passenger'], isNull);
      expect(result.extractedText, 'AIR INDIA');
      expect(result.extractionMethod, 'ocr');
    });

    test('tolerates a missing or non-text extracted_text', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'extracted_text': 12,
          'ticket': {'transport_type': 'bus'},
        }),
      );

      expect(result.extractedText, '');
      expect(result.extractionMethod, isNull);
    });
  });

  group('malformed 200 responses', () {
    test('not JSON', () {
      expect(
        failure(200, '<html>oops</html>').kind,
        TicketUploadErrorKind.invalidResponse,
      );
    });

    test('empty body', () {
      expect(failure(200, '').kind, TicketUploadErrorKind.invalidResponse);
    });

    test('JSON that is not an object', () {
      expect(failure(200, '[1,2]').kind, TicketUploadErrorKind.invalidResponse);
      expect(failure(200, '"hi"').kind, TicketUploadErrorKind.invalidResponse);
    });

    test('no ticket object, or an empty or wrongly typed one', () {
      for (final body in [
        '{"status":"parsed"}',
        '{"ticket":{}}',
        '{"ticket":"flight"}',
        '{"ticket":null}',
        '{"ticket":[1]}',
      ]) {
        expect(failure(200, body).kind, TicketUploadErrorKind.invalidResponse);
      }
    });

    test('the whole response is never mistaken for a ticket', () {
      expect(
        failure(200, '{"transport_type":"flight"}').kind,
        TicketUploadErrorKind.invalidResponse,
      );
    });
  });

  group('error statuses', () {
    test('401 and 403 ask the user to sign in again', () {
      expect(
        failure(401, '{"detail":"x"}').kind,
        TicketUploadErrorKind.unauthorized,
      );
      expect(failure(403, '').kind, TicketUploadErrorKind.unauthorized);
      expect(failure(401, '').message.contains('sign in'), isTrue);
    });

    test('413 shows the server message, or a default', () {
      expect(
        failure(
          413,
          '{"detail":"The file exceeds the 15 MB upload limit"}',
        ).message,
        'The file exceeds the 15 MB upload limit',
      );
      expect(failure(413, '').kind, TicketUploadErrorKind.tooLarge);
      expect(failure(413, '').message.contains('15 MB'), isTrue);
    });

    test('400 and 422 pass the server message through', () {
      expect(
        failure(
          400,
          '{"detail":"Unsupported file. Upload a PDF, JPG or PNG."}',
        ).kind,
        TicketUploadErrorKind.unsupported,
      );
      final unreadable = failure(
        422,
        '{"detail":"No readable ticket text was found in this file"}',
      );
      expect(unreadable.kind, TicketUploadErrorKind.unreadable);
      expect(
        unreadable.message,
        'No readable ticket text was found in this file',
      );
    });

    test('FastAPI validation errors (a list) are flattened', () {
      final error = failure(
        422,
        jsonEncode({
          'detail': [
            {
              'msg': 'Field required',
              'loc': ['body', 'file'],
            },
          ],
        }),
      );

      expect(error.message, 'Field required');
    });

    test('503 with a detail (OCR unavailable) is shown', () {
      final error = failure(503, '{"detail":"OCR is unavailable."}');

      expect(error.kind, TicketUploadErrorKind.server);
      expect(error.message, 'OCR is unavailable.');
    });

    test('HTML error pages from a proxy do not leak into the message', () {
      final error = failure(502, '<html>Bad gateway</html>');

      expect(error.kind, TicketUploadErrorKind.server);
      expect(error.message.contains('<html>'), isFalse);
      expect(error.message.contains('502'), isTrue);
    });

    test('404 points at a version mismatch', () {
      expect(
        failure(404, '{"detail":"Not Found"}').kind,
        TicketUploadErrorKind.server,
      );
    });
  });

  group('canRetry', () {
    test('only transient failures can be retried', () {
      const retry = [
        TicketUploadErrorKind.timeout,
        TicketUploadErrorKind.network,
        TicketUploadErrorKind.server,
        TicketUploadErrorKind.fileAccess,
      ];
      for (final kind in TicketUploadErrorKind.values) {
        expect(TicketUploadException(kind, 'x').canRetry, retry.contains(kind));
      }
    });
  });
}
