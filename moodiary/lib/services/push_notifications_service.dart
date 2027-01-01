import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'session_store.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // If Firebase is not configured on this build, skip background setup.
  }
}

class PushNotificationsService {
  PushNotificationsService._()
    : _getToken = (() => FirebaseMessaging.instance.getToken()),
      _deleteToken = (() => FirebaseMessaging.instance.deleteToken());

  @visibleForTesting
  PushNotificationsService.forTest({
    required Future<String?> Function() getToken,
    required Future<void> Function() deleteToken,
  }) : _getToken = getToken,
       _deleteToken = deleteToken,
       _firebaseReady = true;

  static final PushNotificationsService instance = PushNotificationsService._();

  /// Set while this phone may still get messages for an account that left.
  static const _forgetKey = 'push_forget_account';
  static const _patience = Duration(seconds: 3);

  final Future<String?> Function() _getToken;
  final Future<void> Function() _deleteToken;

  StreamSubscription<String>? _tokenRefreshSub;
  bool _initialized = false;
  bool _firebaseReady = false;

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;

    try {
      await Firebase.initializeApp();
      _firebaseReady = true;
    } catch (_) {
      _firebaseReady = false;
      _initialized = true;
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final messaging = FirebaseMessaging.instance;
    _initialized = true;
    await finishForgetting();
    unawaited(messaging.setAutoInitEnabled(true));
    unawaited(
      messaging.requestPermission(alert: true, badge: true, sound: true),
    );

    _tokenRefreshSub = messaging.onTokenRefresh.listen((token) {
      unawaited(_registerTokenWithStoredSession(token));
    });

    unawaited(
      messaging
          .getToken()
          .then((token) {
            if (token != null && token.isNotEmpty) {
              return _registerTokenWithStoredSession(token);
            }
          })
          .catchError((_) {}),
    );
  }

  Future<void> syncWithAuthToken(String authToken) async {
    if (!_firebaseReady) return;
    final token = await _getToken();
    if (token == null || token.isEmpty) return;
    await _register(authToken, token);
  }

  /// Stops messages on this phone for the account that used [authToken].
  /// Without a connection, the next start finishes it.
  Future<void> forgetAccount(String authToken) async {
    if (kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_forgetKey, true);
    if (!_firebaseReady) return;
    try {
      await _unregister(authToken).timeout(_patience);
      await prefs.remove(_forgetKey);
    } catch (_) {
      // Offline, or the login has ended: drop the phone's own token instead.
      await finishForgetting();
    }
  }

  @visibleForTesting
  Future<void> finishForgetting() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_forgetKey) != true) return;
    try {
      await _deleteToken().timeout(_patience);
      await prefs.remove(_forgetKey);
    } catch (_) {
      // Still offline; the next start tries again.
    }
  }

  Future<void> _unregister(String authToken) async {
    final token = await _getToken();
    if (token == null || token.isEmpty) return;
    await AuthService.instance.removePushToken(
      authToken: authToken,
      pushToken: token,
    );
  }

  Future<void> _register(String authToken, String token) async {
    await AuthService.instance.registerPushToken(
      authToken: authToken,
      pushToken: token,
    );
    // The server took the token from every other account.
    if (await SessionStore.instance.readToken() != authToken) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_forgetKey);
  }

  Future<void> _registerTokenWithStoredSession(String token) async {
    final authToken = await SessionStore.instance.readToken();
    if (authToken == null || authToken.isEmpty) return;
    try {
      await _register(authToken, token);
    } catch (_) {
      // Fail silently to avoid disrupting app flow on temporary network issues.
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
  }
}
