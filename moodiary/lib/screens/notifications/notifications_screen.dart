import 'dart:async';

import 'package:flutter/material.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../services/auth_service.dart';
import '../../services/inbox.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../widgets/motion.dart';
import '../../widgets/phone_header.dart';
import '../app_shell.dart';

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load notifications: $e')),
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not mark as read: $e')));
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
    final chat = payload['friendshipId']?.toString();
    switch (item['type']) {
      case 'friend_message' || 'friend_accepted' when chat != null:
        LaptopNav.instance.openChat(chat);
      case 'friend_message' ||
          'friend_accepted' ||
          'friend_request' ||
          'friend_removed':
        LaptopNav.instance.open(MoodiaryTab.buddies);
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      await AuthService.instance.markAllNotificationsRead(
        authToken: _authToken,
      );
      await _load(reset: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not mark all as read: $e')));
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete notification: $e')),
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
    return item['type']?.toString() ?? 'Notification';
  }

  String _title(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? 'notification';
    final title = (item['payload'] as Map?)?['title']?.toString() ?? '';
    if (title.isNotEmpty) return title;
    switch (type) {
      case 'friend_message':
        return 'New message';
      case 'friend_removed':
        return 'Friendship update';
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
    if (LaptopScope.of(context)) return _NotificationsLaptop(page: this);
    return Scaffold(
      backgroundColor: context.mdScaffold,
      body: Column(
        children: [
          PhoneHeader(
            title: 'Notifications',
            actions: [
              IconButton(
                onPressed: () => _setUnreadOnly(!_showUnreadOnly),
                isSelected: _showUnreadOnly,
                tooltip: _showUnreadOnly ? 'Show all' : 'Show unread only',
                icon: const Icon(Icons.filter_list_rounded),
                selectedIcon: const Icon(Icons.filter_list_off_rounded),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loading ? null : () => _load(reset: true),
                icon: const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'Mark all as read',
                onPressed: _unreadCount == 0 ? null : _markAllAsRead,
                icon: const Icon(Icons.done_all_rounded),
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                ? Center(
                    child: Text(
                      _showUnreadOnly
                          ? 'You have read everything.'
                          : 'No notifications yet.',
                    ),
                  )
                : NotificationListener<ScrollNotification>(
                    onNotification: _loadMoreNearEnd,
                    child: ListView.separated(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      itemCount: _items.length + (_loadingMore ? 1 : 0),
                      separatorBuilder: (_, index) => const Divider(height: 0),
                      itemBuilder: (context, index) {
                        if (index >= _items.length) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }

                        final item = _items[index];
                        final id = item['id']?.toString() ?? '';
                        final isRead = item['isRead'] as bool? ?? false;
                        final createdAt = DateTime.tryParse(
                          item['createdAt']?.toString() ?? '',
                        );

                        return Dismissible(
                          key: ValueKey('notif-$id'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: Colors.redAccent,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                            ),
                          ),
                          onDismissed: (_) => _deleteItem(id),
                          child: Reveal(
                            id: 'notification-$id',
                            child: ListTile(
                              onTap: () => _openItem(item),
                              leading: Icon(_icon(item)),
                              title: Text(
                                _title(item),
                                style: TextStyle(
                                  fontWeight: isRead
                                      ? FontWeight.w500
                                      : FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                _subtitle(item),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (createdAt != null)
                                    Text(
                                      '${createdAt.month.toString().padLeft(2, '0')}/${createdAt.day.toString().padLeft(2, '0')}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  if (!isRead)
                                    IconButton(
                                      onPressed: id.isEmpty
                                          ? null
                                          : () => _markAsRead(id),
                                      tooltip: 'Mark as read',
                                      icon: const Icon(Icons.check_rounded),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
