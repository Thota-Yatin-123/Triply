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

    test('exposes status and warnings without changing the ticket', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'status': 'partial',
          'warnings': ['carrier_code_corrected_from_ocr', 7],
          'ticket': {'transport_type': 'flight'},
        }),
      );

      expect(result.isPartial, isTrue);
      expect(result.foundNoTicket, isFalse);
      expect(result.warnings, ['carrier_code_corrected_from_ocr']);
      expect(result.ticket['transport_type'], 'flight');
    });

    test('no_ticket_found with ticket null and tickets [] is accepted', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'status': 'no_ticket_found',
          'ticket': null,
          'tickets': [],
          'extracted_text': 'hello',
        }),
      );

      expect(result.foundNoTicket, isTrue);
      expect(result.isPartial, isFalse);
      expect(result.ticket, isEmpty);
      expect(result.extractedText, 'hello');
    });

    test('no_ticket_found with an all-null ticket object is accepted', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'status': 'no_ticket_found',
          'ticket': {'transport_type': 'unknown', 'origin': null},
          'tickets': [],
        }),
      );

      expect(result.foundNoTicket, isTrue);
      expect(result.ticket['origin'], isNull);
    });

    test('no_ticket_found rejects non-null non-map ticket values', () {
      for (final ticket in ['text', 5, ['invalid']]) {
        expect(
          () => parseTicketResponse(
            200,
            jsonEncode({
              'status': 'no_ticket_found',
              'ticket': ticket,
              'tickets': [],
            }),
          ),
          throwsA(isA<TicketUploadException>()),
        );
      }
    });

    test('a parsed response keeps its ticket and is not flagged', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'status': 'parsed',
          'ticket': {'transport_type': 'flight', 'service_number': '6E 2134'},
          'tickets': [
            {'transport_type': 'flight'},
          ],
        }),
      );

      expect(result.status, 'parsed');
      expect(result.foundNoTicket, isFalse);
      expect(result.isPartial, isFalse);
      expect(result.ticket['service_number'], '6E 2134');
    });

    test('parsed or partial without a usable ticket is rejected', () {
      for (final status in ['parsed', 'partial', null]) {
        for (final ticket in [null, <String, dynamic>{}, 'text', 5]) {
          final error = failure(
            200,
            jsonEncode({
              if (status != null) 'status': status,
              'ticket': ticket,
              'tickets': [],
            }),
          );
          expect(error.kind, TicketUploadErrorKind.invalidResponse);
        }
      }
    });

    test('a response with no ticket key at all is rejected', () {
      final error = failure(200, jsonEncode({'status': 'parsed'}));
      expect(error.kind, TicketUploadErrorKind.invalidResponse);
    });

    test('an older backend without status is treated as before', () {
      final result = parseTicketResponse(
        200,
        jsonEncode({
          'ticket': {'transport_type': 'bus'},
        }),
      );

      expect(result.status, isNull);
      expect(result.foundNoTicket, isFalse);
      expect(result.isPartial, isFalse);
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
