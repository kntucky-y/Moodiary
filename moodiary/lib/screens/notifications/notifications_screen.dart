import 'dart:async';

import 'package:flutter/material.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../services/auth_service.dart';
import '../../services/inbox.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/in_app_notifications.dart';
import '../../widgets/folding.dart';
import '../../widgets/glass.dart';
import '../../widgets/loading_shapes.dart';
import '../../widgets/motion.dart';
import '../../widgets/page_note.dart';

part 'notifications_laptop.dart';

class NotificationsScreen extends StatefulWidget implements LaptopWidePage {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _pageSize = 20;

  String _authToken = '';
  bool _loading = true;
  bool _failed = false;
  bool _loadingMore = false;
  bool _showUnreadOnly = false;
  bool _hasMore = true;
  int _offset = 0;
  int _unreadCount = 0;
  final List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _authToken = await SessionStore.instance.readToken() ?? '';
    await _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_authToken.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasMore = false;
      });
      return;
    }

    if (reset) {
      setState(() {
        _loading = true;
        _failed = false;
        _offset = 0;
        _hasMore = true;
      });
    } else {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final response = await AuthService.instance.getNotifications(
        authToken: _authToken,
        limit: _pageSize,
        offset: reset ? 0 : _offset,
        unreadOnly: _showUnreadOnly,
      );

      final incoming = response['items'] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() {
        if (reset) {
          _items
            ..clear()
            ..addAll(incoming);
        } else {
          _items.addAll(incoming);
        }
        _offset = (reset ? 0 : _offset) + incoming.length;
        _hasMore = response['hasMore'] as bool? ?? false;
        _unreadCount = response['unreadCount'] as int? ?? 0;
      });
      if (reset) unawaited(Inbox.instance.refresh());
    } catch (e) {
      if (!mounted) return;
      if (_items.isEmpty) {
        setState(() => _failed = true);
      } else {
        showProblem(
          'Could not load your notifications.',
          retry: () => _load(reset: reset),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _markAsRead(String id) async {
    try {
      await AuthService.instance.markNotificationRead(
        authToken: _authToken,
        notificationId: id,
      );
      await _load(reset: true);
    } catch (e) {
      if (!mounted) return;
      showProblem('Could not mark it as read. Please try again.');
    }
  }

  /// Marks it as read and opens what it is about.
  void _openItem(Map<String, dynamic> item) {
    final id = item['id']?.toString() ?? '';
    if (id.isNotEmpty && item['isRead'] != true) {
      unawaited(
        AuthService.instance
            .markNotificationRead(authToken: _authToken, notificationId: id)
            .then((_) => Inbox.instance.refresh())
            // It stays unread; what it is about opens all the same.
            .catchError((_) {}),
      );
      setState(() => item['isRead'] = true);
    }
    final payload = item['payload'] as Map<String, dynamic>? ?? const {};
    LaptopNav.instance.openNews(
      item['type'],
      payload['friendshipId']?.toString(),
    );
  }

  Future<void> _markAllAsRead() async {
    try {
      await AuthService.instance.markAllNotificationsRead(
        authToken: _authToken,
      );
      await _load(reset: true);
    } catch (e) {
      if (!mounted) return;
      showProblem('Could not mark them as read.', retry: _markAllAsRead);
    }
  }

  Future<void> _deleteItem(String id) async {
    try {
      await AuthService.instance.deleteNotification(
        authToken: _authToken,
        notificationId: id,
      );
      setState(() {
        _items.removeWhere((item) => item['id'] == id);
      });
      await _load(reset: true);
    } catch (e) {
      if (!mounted) return;
      showProblem(
        'Could not delete the notification.',
        retry: () => _deleteItem(id),
      );
    }
  }

  String _subtitle(Map<String, dynamic> item) {
    final payload = item['payload'] as Map<String, dynamic>? ?? const {};
    final text = payload['text']?.toString();
    final message = payload['message']?.toString();
    final from = payload['from'] as Map<String, dynamic>?;
    final fromName = from?['name']?.toString();

    if (text != null && text.isNotEmpty) {
      return fromName != null ? '$fromName: $text' : text;
    }
    if (message != null && message.isNotEmpty) {
      return message;
    }
    return 'Tap to open.';
  }

  String _title(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'notification';
    final title = (item['payload'] as Map?)?['title']?.toString() ?? '';
    if (title.isNotEmpty) return title;
    switch (type) {
      case 'friend_message':
        return 'New message';
      case 'friend_removed':
        return 'Buddy removed';
      case 'friend_request':
        return 'Friend request';
      default:
        return 'Notification';
    }
  }

  IconData _icon(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'notification';
    switch (type) {
      case 'friend_message':
        return Icons.chat_bubble_outline;
      case 'friend_removed':
        return Icons.person_remove_alt_1_outlined;
      case 'friend_request':
        return Icons.person_add_alt_1_outlined;
      case 'friend_accepted':
        return Icons.how_to_reg_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  void _setUnreadOnly(bool value) {
    setState(() => _showUnreadOnly = value);
    _load(reset: true);
  }

  bool _loadMoreNearEnd(ScrollNotification notification) {
    if (notification.metrics.pixels >=
        notification.metrics.maxScrollExtent - 120) {
      _load(reset: false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return _NotificationsLaptop(page: this);
  }
}
