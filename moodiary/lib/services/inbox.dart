import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../laptop/laptop_nav.dart';
import 'auth_service.dart';
import 'realtime_notifications.dart';
import 'session_store.dart';

/// Counts what is waiting for the person: the numbers on the bell and on
/// Community.
class Inbox {
  Inbox._();

  static final Inbox instance = Inbox._();

  /// Unread notifications of any kind.
  final ValueNotifier<int> unread = ValueNotifier<int>(0);

  /// Unread messages from buddies.
  final ValueNotifier<int> messages = ValueNotifier<int>(0);

  /// Friend requests waiting for an answer.
  final ValueNotifier<int> requests = ValueNotifier<int>(0);

  /// Messages and requests together.
  int get community => messages.value + requests.value;

  StreamSubscription<Map<String, dynamic>>? _updates;

  /// Chats that got messages while they were on screen.
  final Set<String> _readOnScreen = {};

  void start() {
    _updates?.cancel();
    _updates = RealtimeNotifications.instance.stream.listen((update) {
      final chat = update['friendshipId']?.toString();
      if (update['type'] == 'friend_message' &&
          chat != null &&
          LaptopNav.instance.isReading(chat)) {
        // The server hears about these once, when the chat closes.
        _readOnScreen.add(chat);
      } else {
        refresh();
      }
    });
    refresh();
  }

  void stop() {
    _updates?.cancel();
    _updates = null;
    _readOnScreen.clear();
    for (final count in [unread, messages, requests]) {
      count.value = 0;
    }
  }

  Future<void> refresh() async {
    final token = await SessionStore.instance.readToken();
    if (token == null) return;
    Future<Map<String, dynamic>?> load(String path) async {
      try {
        final response = await http.get(
          Uri.parse('$kBackendBaseUrl$path'),
          headers: {'Authorization': 'Bearer $token'},
        );
        if (response.statusCode != 200) return null;
        return jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        // The counts are hints; the pages show their own errors.
        return null;
      }
    }

    final (friends, notifications) = await (
      load('/api/friends'),
      load('/api/notifications?limit=1'),
    ).wait;
    // Logged out while this loaded.
    if (_updates == null) return;
    if (friends != null) {
      final incoming = (friends['pending'] as Map?)?['incoming'] as List?;
      requests.value = incoming?.length ?? 0;
    }
    if (notifications != null) {
      unread.value = notifications['unreadCount'] as int? ?? 0;
      messages.value = notifications['unreadMessages'] as int? ?? 0;
    }
  }

  /// Marks a chat's messages as read, when there may be any.
  Future<void> readChat(String friendshipId) async {
    final seen = _readOnScreen.remove(friendshipId);
    if (!seen && messages.value == 0) return;
    final token = await SessionStore.instance.readToken();
    if (token == null) return;
    try {
      await AuthService.instance.markAllNotificationsRead(
        authToken: token,
        friendshipId: friendshipId,
      );
    } catch (_) {
      // They stay unread, and the next visit tries again.
    }
    await refresh();
  }
}
