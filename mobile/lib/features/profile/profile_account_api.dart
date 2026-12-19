import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/config/triply_config.dart';

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Authenticated backend call that permanently deletes the signed-in account.
///
/// Uses the user's own access token only. Supabase service-role credentials
/// live on the backend and are never present in the app.
abstract final class ProfileAccountApi {
  static Future<void> deleteAccount({required String accessToken}) async {
    final base = TriplyConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/account/me');

    final http.Response response;
    try {
      debugPrint('TRIPLY DELETE: sending request');
      response = await http
          .delete(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const AccountDeletionException(
        'The server took too long to respond. Check your connection and try again.',
      );
    } on http.ClientException catch (error) {
      debugPrint('TRIPLY DELETE: network error $error');
      throw const AccountDeletionException(
        'Could not reach Triply. Check your connection and try again.',
      );
    }

    debugPrint('TRIPLY DELETE: HTTP ${response.statusCode}');
    if (response.statusCode >= 200 && response.statusCode < 300) return;

    throw AccountDeletionException(_messageFor(response));
  }

  static String _messageFor(http.Response response) {
    switch (response.statusCode) {
      case 401:
        return 'Your session has expired. Please sign out, sign back in and try again. Your account has not been deleted.';
      case 403:
        return 'You do not have permission to delete this account. Your account has not been deleted.';
      case 404:
        return 'We could not find your account on the server. Your account has not been deleted.';
      case 429:
        return 'Too many attempts. Please wait a moment and try again.';
    }
    if (response.statusCode >= 500) {
      return 'Triply had a problem on its side. Your account has not been deleted. Please try again later.';
    }

    // FastAPI-style {"detail": "..."} for other 4xx responses.
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['detail'] is String) {
        final detail = (body['detail'] as String).trim();
        if (detail.isNotEmpty && detail.length <= 140) {
          return '$detail Your account has not been deleted.';
        }
      }
    } catch (_) {}
    return 'Could not delete your account (error ${response.statusCode}). Your account has not been deleted.';
  }
}
