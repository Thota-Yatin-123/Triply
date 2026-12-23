import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/triply_config.dart';

@pragma('vm:entry-point')
Future<void> triplyFirebaseBackgroundHandler(RemoteMessage message) async {}

class TriplyNotifications {
  TriplyNotifications._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'triply_updates',
    'Triply Updates',
    description: 'Travel reminders and journey updates.',
    importance: Importance.max,
  );
  static StreamSubscription<String>? _registrationSubscription;
  static StreamSubscription<AuthState>? _authSubscription;

  static String? _installationId;
  static Session? _session;
  static bool _permissionGranted = false;
  static bool _initialized = false;

  static String get _baseUrl =>
      TriplyConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');

  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await _initializeLocalNotifications();
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onBackgroundMessage(triplyFirebaseBackgroundHandler);

    _registrationSubscription = _messaging.onRegistered.listen(
      (installationId) {
        _installationId = installationId;
        debugPrint('Triply Firebase installation registered.');
        _syncDevice();
      },
      onError: (Object error) {
        debugPrint('Firebase registration error: $error');
      },
    );

    FirebaseMessaging.onMessage.listen((message) {
      debugPrint('Triply notification received: ${message.messageId}');
      unawaited(_showForegroundNotification(message));
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('Triply notification opened: ${message.messageId}');
    });
  }

  static Future<void> _initializeLocalNotifications() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    await _localNotifications.initialize(settings: settings);

    final android = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await android?.createNotificationChannel(_channel);
    debugPrint('Triply local notifications initialized.');
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;

    final title =
        message.notification?.title ?? message.data['title']?.toString();
    final body = message.notification?.body ?? message.data['body']?.toString();

    if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) {
      return;
    }

    try {
      await _localNotifications.show(
        id:
            message.messageId?.hashCode ??
            DateTime.now().millisecondsSinceEpoch.remainder(2147483647),
        title: title ?? 'Triply',
        body: body ?? 'You have a travel update.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'triply_updates',
            'Triply Updates',
            channelDescription: 'Travel reminders and journey updates.',
            importance: Importance.max,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (error) {
      debugPrint('Foreground notification display failed: $error');
    }
  }

  // Call only after Supabase has been initialized.
  static void configureAuth() {
    _authSubscription?.cancel();

    final auth = Supabase.instance.client.auth;

    _authSubscription = auth.onAuthStateChange.listen((state) {
      final session = state.session;

      if (session == null) {
        _removePreviousDevice();
        return;
      }

      _activateSession(session);
    });

    final currentSession = auth.currentSession;
    if (currentSession != null) {
      _activateSession(currentSession);
    }
  }

  static Future<void> _activateSession(Session session) async {
    final previousUserId = _session?.user.id;

    if (previousUserId != null && previousUserId != session.user.id) {
      await _unregisterDevice(_session!);
      _permissionGranted = false;
    }

    _session = session;

    if (!_permissionGranted) {
      await _requestPermission();
    }

    if (_permissionGranted) {
      await _messaging.register();
      await _syncDevice();
    }
  }

  static Future<void> _requestPermission() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _permissionGranted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (error) {
      debugPrint('Notification permission error: $error');
    }
  }

  static Future<void> _syncDevice() async {
    final session = _session;
    final installationId = _installationId;

    if (!_permissionGranted ||
        session == null ||
        installationId == null ||
        kIsWeb) {
      return;
    }

    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => null,
    };

    if (platform == null) return;

    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/notifications/devices'),
            headers: {
              'Authorization': 'Bearer ${session.accessToken}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'installation_id': installationId,
              'platform': platform,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('Triply notification device registered with backend.');
      } else {
        debugPrint(
          'Notification device registration failed: ${response.statusCode}',
        );
      }
    } catch (error) {
      debugPrint('Notification backend connection failed: $error');
    }
  }

  static Future<void> _unregisterDevice(Session session) async {
    final installationId = _installationId;
    if (installationId == null || kIsWeb) return;

    try {
      await http
          .delete(
            Uri.parse(
              '$_baseUrl/notifications/devices/'
              '${Uri.encodeComponent(installationId)}',
            ),
            headers: {'Authorization': 'Bearer ${session.accessToken}'},
          )
          .timeout(const Duration(seconds: 15));
    } catch (error) {
      debugPrint('Notification device unregistration failed: $error');
    }
  }

  static Future<void> _removePreviousDevice() async {
    final previousSession = _session;
    if (previousSession != null) {
      await _unregisterDevice(previousSession);
    }

    _session = null;
    _permissionGranted = false;
  }

  static Future<Map<String, dynamic>> sendTestPush(Session session) async {
    final response = await http
        .post(
          Uri.parse('$_baseUrl/notifications/test-push'),
          headers: {
            'Authorization': 'Bearer ${session.accessToken}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'title': 'Triply Test',
            'body': 'Your Triply notifications are working!',
          }),
        )
        .timeout(const Duration(seconds: 20));

    final decoded = jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = decoded is Map ? decoded['detail']?.toString() : null;
      throw Exception(detail ?? 'Push test failed (${response.statusCode}).');
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected response from notification server.');
    }

    return decoded;
  }

  static Future<void> dispose() async {
    await _registrationSubscription?.cancel();
    await _authSubscription?.cancel();
    _initialized = false;
  }
}
