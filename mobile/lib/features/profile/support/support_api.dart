import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/triply_config.dart';

class SupportApiException implements Exception {
  const SupportApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupportApi {
  static String get _base =>
      TriplyConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');

  static Future<Map<String, String>> _headers() async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      throw const SupportApiException('Please sign in again.');
    }

    return {
      'Authorization': 'Bearer ${session.accessToken}',
      'Content-Type': 'application/json',
    };
  }

  static dynamic _decode(http.Response response) {
    dynamic data;
    try {
      data = response.body.isEmpty ? null : jsonDecode(response.body);
    } catch (_) {
      data = null;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = data is Map ? data['detail'] : null;
      throw SupportApiException(
        detail is String ? detail : 'Support request failed. Please try again.',
      );
    }

    return data;
  }

  static Future<List<Map<String, dynamic>>> listTickets() async {
    try {
      final response = await http
          .get(Uri.parse('$_base/support/tickets'), headers: await _headers())
          .timeout(const Duration(seconds: 25));

      final data = _decode(response);
      if (data is! List) return [];
      return data.whereType<Map>().map((item) {
        return Map<String, dynamic>.from(item);
      }).toList();
    } on TimeoutException {
      throw const SupportApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const SupportApiException('Unable to connect to Triply.');
    }
  }

  static Future<Map<String, dynamic>> createTicket({
    required String subject,
    required String category,
    required String description,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_base/support/tickets'),
            headers: await _headers(),
            body: jsonEncode({
              'subject': subject,
              'category': category,
              'description': description,
            }),
          )
          .timeout(const Duration(seconds: 25));

      final data = _decode(response);
      if (data is! Map) {
        throw const SupportApiException('Invalid server response.');
      }
      return Map<String, dynamic>.from(data);
    } on TimeoutException {
      throw const SupportApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const SupportApiException('Unable to connect to Triply.');
    }
  }

  static Future<Map<String, dynamic>> getTicket(String ticketId) async {
    try {
      final response = await http
          .get(
            Uri.parse('$_base/support/tickets/$ticketId'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 25));

      final data = _decode(response);
      if (data is! Map) {
        throw const SupportApiException('Invalid server response.');
      }
      return Map<String, dynamic>.from(data);
    } on TimeoutException {
      throw const SupportApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const SupportApiException('Unable to connect to Triply.');
    }
  }

  static Future<Map<String, dynamic>> sendMessage({
    required String ticketId,
    required String message,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_base/support/tickets/$ticketId/messages'),
            headers: await _headers(),
            body: jsonEncode({'message': message}),
          )
          .timeout(const Duration(seconds: 25));

      final data = _decode(response);
      if (data is! Map) {
        throw const SupportApiException('Invalid server response.');
      }
      return Map<String, dynamic>.from(data);
    } on TimeoutException {
      throw const SupportApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const SupportApiException('Unable to connect to Triply.');
    }
  }
}
