import 'dart:async';

import 'package:flutter/widgets.dart';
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
  static const _pausedMessage =
      'Live updates are paused. New messages show when you open a page.';

  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();

  io.Socket? _socket;
  StreamSubscription<Map<String, dynamic>>? _demoSubscription;
  String? _token;
  bool _connecting = false;
  bool _paused = false;
  final _LifecycleObserver _lifecycleObserver = _LifecycleObserver();

  Stream<Map<String, dynamic>> get stream => _controller.stream;

  /// The login that live updates use, or null when they are off.
  @visibleForTesting
  String? get token => _token;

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
        handleNotification,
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
          _paused = false;
          InAppNotifications.instance.closeProblem(_pausedMessage);
        })
        ..on('notifications:new', handleNotification)
        ..onError((_) => _notifyConnectionIssue())
        ..onConnectError((_) => _notifyConnectionIssue());
    } finally {
      _connecting = false;
    }
  }

  Future<String?> _loadToken() async {
    return SessionStore.instance.readToken();
  }

  @visibleForTesting
  void handleNotification(dynamic data) {
    if (data is! Map) return;
    final payload = Map<String, dynamic>.from(data);
    final type = payload['type'] as String? ?? 'update';
    final title = payload['title'] as String? ?? _titleFor(type, payload);
    final message =
        payload['message'] as String? ??
        payload['text'] as String? ??
        'You have a new update.';
    final chat = payload['friendshipId'];
    final from = payload['from'];
    final name = from is Map ? from['name'] : null;
    if (!LaptopNav.instance.isReading(chat)) {
      InAppNotifications.instance.showFromPerson(
        name: name is String && name.isNotEmpty ? name : title,
        message: type == 'friend_message' ? message : _said(name, message),
        group: type == 'friend_message' ? chat : null,
        onOpen: () => LaptopNav.instance.openNews(type, chat?.toString()),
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

  /// "Mika wants to be your buddy" under Mika's name needs no second "Mika".
  String _said(Object? name, String message) {
    if (name is! String || !message.startsWith('$name ')) return message;
    final rest = message.substring(name.length + 1);
    return rest.isEmpty ? message : rest[0].toUpperCase() + rest.substring(1);
  }

  void _notifyConnectionIssue() {
    if (_lifecycleObserver.state != AppLifecycleState.resumed) {
      return;
    }
    if (_paused) return;
    _paused = true;
    showProblem(
      _pausedMessage,
      retry: () {
        _paused = false;
        _socket?.connect();
      },
    );
  }

  void disconnect() {
    _demoSubscription?.cancel();
    _demoSubscription = null;
    _socket?.dispose();
    _socket = null;
    _token = null;
    _paused = false;
    InAppNotifications.instance.clear();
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
