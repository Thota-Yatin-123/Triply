import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Turns an exception into a short, human message for the Profile screen.
String profileErrorMessage(Object error, {required String fallback}) {
  if (error is AuthException) {
    final message = error.message.trim();
    final lower = message.toLowerCase();
    if (lower.contains('reauthentic')) {
      return 'For security, please sign out and sign back in, then try again.';
    }
    if (lower.contains('different from the old password') ||
        (lower.contains('same') && lower.contains('password'))) {
      return 'Your new password must be different from your current one.';
    }
    return message.isEmpty ? fallback : message;
  }
  if (error is TimeoutException) {
    return 'That took too long. Check your connection and try again.';
  }
  if (error is http.ClientException) {
    return 'Could not reach Triply. Check your connection and try again.';
  }
  return fallback;
}

/// Opens [uri] in the browser / mail app. Returns false if nothing handled it.
Future<bool> openExternalLink(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (error) {
    debugPrint('Could not open $uri: $error');
    return false;
  }
}
