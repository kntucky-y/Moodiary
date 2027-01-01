import 'dart:async';

import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../demo/demo_config.dart';
import '../demo/demo_realtime.dart';
import '../laptop/laptop_nav.dart';
import '../utils/in_app_notifications.dart';
import 'auth_service.dart';
import 'local_notifications_service.dart';
import 'session_store.dart';

class RealtimeNotifications {
  RealtimeNotifications._() {
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
  }

  static final RealtimeNotifications instance = RealtimeNotifications._();
  static const _kBaseUrl = kBackendBaseUrl;

  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  io.Socket? _socket;
  StreamSubscription<Map<String, dynamic>>? _demoSubscription;
  String? _token;
  bool _connecting = false;
  DateTime? _lastIssueAt;
  String? _lastIssueMessage;
  final _LifecycleObserver _lifecycleObserver = _LifecycleObserver();

  Stream<Map<String, dynamic>> get stream => _controller.stream;

  void emitLocal(Map<String, dynamic> payload) {
    _controller.add(payload);
  }

  Future<void> ensureConnected({String? token}) async {
    final resolvedToken = token ?? _token ?? await _loadToken();
    if (resolvedToken == null) {
      disconnect();
      return;
    }
    if (kDemoMode) {
      // The demo API runs in this tab, so its notifications arrive on a
      // local stream instead of a socket.
      _token = resolvedToken;
      _demoSubscription ??= DemoRealtime.instance.notifications.listen(
        _handleNotification,
      );
      return;
    }
    if (_socket != null && _socket!.connected && resolvedToken == _token) {
      return;
    }
    _token = resolvedToken;
    await _connect();
  }

  Future<void> _connect() async {
    if (_connecting) return;
    _connecting = true;
    try {
      _socket?.dispose();
      _socket = io.io(
        _kBaseUrl,
        io.OptionBuilder()
            .setTransports(['websocket', 'polling'])
            // Without this the library reuses an old connection and its login.
            .enableForceNew()
            .setAuth({'token': _token})
            .enableReconnection()
            .setReconnectionAttempts(5)
            .setReconnectionDelay(800)
            .setReconnectionDelayMax(4000)
            .disableAutoConnect()
            .build(),
      );
      _socket!
        ..connect()
        ..onConnect((_) {
          _lastIssueAt = null;
          _lastIssueMessage = null;
        })
        ..on('notifications:new', _handleNotification)
        ..onError((err) => _notifyConnectionIssue(err.toString()))
        ..onConnectError((err) => _notifyConnectionIssue(err.toString()));
    } finally {
      _connecting = false;
    }
  }

  Future<String?> _loadToken() async {
    return SessionStore.instance.readToken();
  }

  void _handleNotification(dynamic data) {
    if (data is! Map) return;
    final payload = Map<String, dynamic>.from(data);
    final type = payload['type'] as String? ?? 'update';
    final title = payload['title'] as String? ?? _titleFor(type, payload);
    final message =
        payload['message'] as String? ??
        payload['text'] as String? ??
        'You have a new update.';
    final icon = _iconFor(type);
    if (!LaptopNav.instance.isReading(payload['friendshipId'])) {
      InAppNotifications.instance.show(
        title: title,
        message: message,
        icon: icon,
      );
    }
    LocalNotificationsService.instance.showInstant(
      title: title,
      message: message,
    );
    _controller.add(payload);
  }

  String _titleFor(String type, Map<String, dynamic> payload) {
    switch (type) {
      case 'friend_message':
        final from = payload['from'];
        if (from is Map && from['name'] is String) {
          return '${from['name']} sent a message';
        }
        return 'New message from your friend';
      case 'friend_removed':
        return 'Friendship ended';
      default:
        return 'Moodiary update';
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'friend_message':
        return Icons.chat_bubble_outline;
      case 'friend_removed':
        return Icons.person_remove_alt_1;
      case 'friend_request':
        return Icons.person_add_alt_1_outlined;
      case 'friend_accepted':
        return Icons.how_to_reg_outlined;
      default:
        return Icons.notifications;
    }
  }

  void _notifyConnectionIssue(String? error) {
    if (_lifecycleObserver.state != AppLifecycleState.resumed) {
      return;
    }
    final copy = _friendlyIssueMessage(error);
    final now = DateTime.now();
    final sameAsLast = _lastIssueMessage == copy;
    final recentlyShown =
        _lastIssueAt != null && now.difference(_lastIssueAt!).inSeconds < 20;
    if (sameAsLast && recentlyShown) {
      return;
    }
    _lastIssueAt = now;
    _lastIssueMessage = copy;
    InAppNotifications.instance.show(
      title: 'Notifications paused',
      message: copy,
      icon: Icons.wifi_off,
    );
  }

  String _friendlyIssueMessage(String? error) {
    final raw = (error ?? '').trim();
    if (raw.isEmpty) {
      return 'Realtime notifications are temporarily unavailable.';
    }
    final normalized = raw.toLowerCase();
    if (normalized.contains('failed host lookup') ||
        normalized.contains('socketexception')) {
      return 'Cannot reach the notification server right now. Check your connection and try again.';
    }
    return 'Realtime notifications are temporarily unavailable.';
  }

  void disconnect() {
    _demoSubscription?.cancel();
    _demoSubscription = null;
    _socket?.dispose();
    _socket = null;
    _token = null;
  }
}

class _LifecycleObserver with WidgetsBindingObserver {
  AppLifecycleState state = AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState nextState) {
    state = nextState;
    if (nextState == AppLifecycleState.resumed) {
      unawaited(RealtimeNotifications.instance.ensureConnected());
    }
  }
}
