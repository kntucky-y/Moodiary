import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../demo/demo_config.dart';
import '../../demo/demo_realtime.dart';
import '../../laptop/drafts.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/realtime_notifications.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/avatar_utils.dart';
import '../../utils/in_app_notifications.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../../widgets/loading_shapes.dart';
import '../../widgets/motion.dart';
import '../../widgets/page_note.dart';
import '../../widgets/phone_header.dart';
import '../../widgets/user_profile_popup.dart';
import '../forums/forums_screen.dart';

part 'friend_chat_laptop.dart';

const _kBaseUrl = kBackendBaseUrl;
const _kMaxMessageLength = 1000;

enum _ChatMenuAction { search, clearChat }

class FriendChatScreen extends StatefulWidget {
  final String friendshipId;
  final String friendUserId;
  final String friendName;
  final String? friendAvatarUrl;
  final String authToken;
  final String userName;
  final int companionId;
  final String companionName;
  final String? friendMoodLabel;
  final String? friendMoodAsset;

  /// Closes the chat when it sits beside the list instead of on its own page.
  final VoidCallback? onClose;

  const FriendChatScreen({
    super.key,
    required this.friendshipId,
    required this.friendUserId,
    required this.friendName,
    this.friendAvatarUrl,
    required this.authToken,
    required this.userName,
    required this.companionId,
    required this.companionName,
    this.friendMoodLabel,
    this.friendMoodAsset,
    this.onClose,
  });

  @override
  State<FriendChatScreen> createState() => _FriendChatScreenState();
}

class _FriendChatScreenState extends State<FriendChatScreen>
    with WidgetsBindingObserver {
  final List<_FriendMessage> _messages = [];

  /// Messages that have not slid in yet.
  final Set<String> _arriving = {};

  /// A sent message gets a new id from the server, but stays the same row.
  final Map<String, String> _rowOf = {};
  late final DraftController _input = DraftController(
    'buddy-${widget.friendshipId}',
  );
  final ScrollController _scrollController = ScrollController();
  final Map<String, ImageProvider<Object>> _avatarImageCache = {};
  bool _loading = true;
  bool _failed = false;
  String? _token;
  String? _userId;
  String _userName = '';
  int _companionId = 1;
  String _companionName = 'Companion';
  io.Socket? _socket;
  StreamSubscription<DemoRoomEvent>? _demoRoomSub;
  bool _sending = false;
  bool _atNewest = true;
  String? _highlightedMessageId;
  bool _isTyping = false;
  bool _friendTyping = false;
  Timer? _typingTimer;
  Timer? _typingPingTimer;
  Timer? _friendTypingTimer;
  StreamSubscription<Map<String, dynamic>>? _notificationSub;
  DateTime? _lastSocketSyncAt;
  Timer? _pollTimer;
  DateTime? _lastPollAt;
  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationSub = RealtimeNotifications.instance.stream.listen(
      _handleRealtimeNotification,
    );
    _startPolling();
    _init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;
    if (state == AppLifecycleState.resumed) {
      _socket?.connect();
      _joinSocketRoom();
      _syncAfterReconnect();
    } else if (state == AppLifecycleState.paused) {
      _stopTyping();
    }
  }

  Future<void> _init() async {
    _token = widget.authToken.trim().isEmpty ? null : widget.authToken;
    _userName = widget.userName;
    _companionId = widget.companionId;
    _companionName = widget.companionName;
    _userId = _deriveUserIdFromToken(_token ?? '');
    _connectSocket();
    await _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (_token == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final resp = await http
          .get(
            Uri.parse('$_kBaseUrl/api/friends/${widget.friendshipId}/messages'),
            headers: {'Authorization': 'Bearer $_token'},
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final List<dynamic> data = jsonDecode(resp.body);
        setState(() {
          _messages
            ..clear()
            ..addAll(
              data.map(
                (j) =>
                    _FriendMessage.fromJson(j as Map<String, dynamic>, _userId),
              ),
            );
          _loading = false;
          _failed = false;
        });
        _scrollToBottom();
      } else {
        _loadFailed();
      }
    } catch (_) {
      if (mounted) _loadFailed();
    }
  }

  void _loadFailed() => setState(() {
    _loading = false;
    _failed = true;
  });

  void _retryHistory() {
    setState(() => _loading = true);
    _loadHistory();
  }

  void _connectSocket() {
    if (_token == null) return;
    final handlers = <String, void Function(dynamic data)>{
      'friends:message': (data) {
        if (data is Map && data['friendshipId'] == widget.friendshipId) {
          final incoming = _FriendMessage.fromJson(
            Map<String, dynamic>.from(data),
            _userId,
          );
          setState(() {
            final exactIndex = _messages.indexWhere((m) => m.id == incoming.id);
            if (exactIndex != -1) {
              _messages[exactIndex] = incoming;
              return;
            }
            final pendingIndex = _messages.lastIndexWhere(
              (m) =>
                  m.pending &&
                  m.text == incoming.text &&
                  (incoming.isMine || _userId == null) &&
                  (incoming.createdAt.difference(m.createdAt).abs() <
                      const Duration(seconds: 15)),
            );
            if (pendingIndex != -1) {
              _rowOf[incoming.id] = _messages[pendingIndex].id;
              _messages[pendingIndex] = incoming;
            } else {
              _messages.add(incoming);
              _arriving.add(incoming.id);
            }
          });
          RealtimeNotifications.instance.emitLocal({
            'type': 'friend_message',
            'friendshipId': widget.friendshipId,
            'text': incoming.text,
            'createdAt': incoming.createdAt.toIso8601String(),
          });
          _scrollToBottom();
        }
      },
      'friends:message:update': (data) {
        if (data is Map && data['friendshipId'] == widget.friendshipId) {
          final updated = _FriendMessage.fromJson(
            Map<String, dynamic>.from(data),
            _userId,
          );
          setState(() {
            final index = _messages.indexWhere((m) => m.id == updated.id);
            if (index != -1) {
              _messages[index] = updated;
            }
          });
        }
      },
      'friends:typing': (data) {
        if (data is! Map || data['friendshipId'] != widget.friendshipId) {
          return;
        }
        final senderId = data['userId']?.toString();
        if (senderId == null || senderId == _userId) return;
        final isTyping = data['isTyping'] == true;
        _friendTypingTimer?.cancel();
        if (isTyping) {
          _friendTypingTimer = Timer(const Duration(seconds: 5), () {
            if (!mounted) return;
            setState(() => _friendTyping = false);
          });
        }
        if (!mounted) return;
        setState(() => _friendTyping = isTyping);
      },
      'friends:removed': (data) {
        if (data is Map && data['friendshipId'] == widget.friendshipId) {
          if (!mounted) return;
          showProblem('You and ${widget.friendName} are not buddies anymore.');
          final close = widget.onClose ?? Navigator.of(context).pop;
          close();
        }
      },
      'friends:error': (data) {
        if (!mounted) return;
        final isMap = data is Map;
        final sameRoom =
            !isMap ||
            data['friendshipId'] == null ||
            data['friendshipId'] == widget.friendshipId;
        if (!sameRoom) return;
        final message = isMap && data['error'] is String
            ? data['error'] as String
            : null;
        final copy = (message == null || message.isEmpty)
            ? 'Chat connection issue. Please try again.'
            : message;
        showProblem(copy);
      },
    };

    if (kDemoMode) {
      // The demo API runs in this tab and publishes room events locally.
      _demoRoomSub = DemoRealtime.instance.roomEvents.listen(
        (event) => handlers[event.event]?.call(event.payload),
      );
      return;
    }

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
        _joinSocketRoom();
        _syncAfterReconnect();
      })
      ..onDisconnect((_) {
        // no-op
      });
    handlers.forEach(_socket!.on);
  }

  void _joinSocketRoom() {
    _socket?.emit('friends:join', {'friendshipId': widget.friendshipId});
  }

  void _syncAfterReconnect() {
    if (_loading) return;
    final now = DateTime.now();
    final last = _lastSocketSyncAt;
    if (last != null && now.difference(last).inSeconds < 3) return;
    _lastSocketSyncAt = now;
    _loadHistory();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      _pollIfNeeded();
    });
  }

  void _pollIfNeeded() {
    if (!mounted || _loading || _token == null) return;
    if (_lifecycleState != AppLifecycleState.resumed) return;
    // Demo room events never drop, so there is nothing to poll for.
    if (kDemoMode || _socket?.connected == true) return;
    final now = DateTime.now();
    final last = _lastPollAt;
    if (last != null && now.difference(last).inSeconds < 10) return;
    _lastPollAt = now;
    _loadHistory();
  }

  Future<void> _sendMessage() async {
    final text = _input.text.trim();
    if (text.isEmpty || _token == null) return;
    if (text.length > _kMaxMessageLength) {
      showProblem(
        'That message is too long. The limit is $_kMaxMessageLength characters.',
      );
      return;
    }
    _stopTyping();
    setState(() => _sending = true);
    _input.clear();

    final optimistic = _FriendMessage(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      text: text,
      createdAt: DateTime.now(),
      isMine: true,
      pending: true,
    );

    _arriving.add(optimistic.id);
    setState(() => _messages.add(optimistic));
    _scrollToBottom();

    try {
      final resp = await http
          .post(
            Uri.parse('$_kBaseUrl/api/friends/${widget.friendshipId}/messages'),
            headers: {
              'Authorization': 'Bearer $_token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'text': text}),
          )
          .timeout(const Duration(seconds: 12));

      if (resp.statusCode != 201) {
        throw Exception('Failed to send message');
      }

      final created = _FriendMessage.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
        _userId,
      );

      if (mounted) {
        setState(() {
          final pendingIndex = _messages.lastIndexWhere(
            (m) => m.id == optimistic.id,
          );
          if (pendingIndex != -1) {
            _rowOf[created.id] = optimistic.id;
            _messages[pendingIndex] = created;
          } else if (_messages.every((m) => m.id != created.id)) {
            _messages.add(created);
          }
        });
      }
      RealtimeNotifications.instance.emitLocal({
        'type': 'friend_message',
        'friendshipId': widget.friendshipId,
        'text': created.text,
        'createdAt': created.createdAt.toIso8601String(),
      });
    } catch (_) {
      if (!mounted) {
        // The chat was closed meanwhile, so keep the text for next time.
        Drafts.texts.putIfAbsent(_input.draftKey, () => text);
        return;
      }
      setState(() {
        _messages.removeWhere((m) => m.id == optimistic.id);
      });
      showProblem('Could not send your message. It is still in the box below.');
      _input.text = text;
      _input.selection = TextSelection.fromPosition(
        TextPosition(offset: _input.text.length),
      );
      _scrollToBottom();
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  Future<void> _deleteMessage(_FriendMessage message) async {
    if (_token == null) return;
    try {
      final resp = await http.delete(
        Uri.parse(
          '$_kBaseUrl/api/friends/${widget.friendshipId}/messages/${message.id}',
        ),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (resp.statusCode == 200) {
        if (!mounted) return;
        setState(() {
          _messages.removeWhere((m) => m.id == message.id);
        });
      } else {
        throw Exception('Failed');
      }
    } catch (_) {
      if (!mounted) return;
      showProblem(
        'Could not delete the message.',
        retry: () => _deleteMessage(message),
      );
    }
  }

  Future<void> _unsendMessage(_FriendMessage message) async {
    if (_token == null) return;
    try {
      final resp = await http.post(
        Uri.parse(
          '$_kBaseUrl/api/friends/${widget.friendshipId}/messages/${message.id}/unsend',
        ),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final payload = data['message'] as Map<String, dynamic>;
        final updated = _FriendMessage.fromJson(payload, _userId);
        if (!mounted) return;
        setState(() {
          final index = _messages.indexWhere((m) => m.id == updated.id);
          if (index != -1) {
            _messages[index] = updated;
          }
        });
      } else {
        throw Exception('Failed');
      }
    } catch (_) {
      if (!mounted) return;
      showProblem(
        'Could not unsend the message.',
        retry: () => _unsendMessage(message),
      );
    }
  }

  Future<void> _clearChat() async {
    if (_token == null) return;
    try {
      final resp = await http.post(
        Uri.parse(
          '$_kBaseUrl/api/friends/${widget.friendshipId}/messages/clear',
        ),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (resp.statusCode == 200) {
        if (!mounted) return;
        setState(() {
          _messages.clear();
        });
      } else {
        throw Exception('Failed');
      }
    } catch (_) {
      if (!mounted) return;
      showProblem('Could not clear the chat.', retry: _clearChat);
    }
  }

  Future<void> _openSearch() async {
    if (_token == null) return;
    final controller = TextEditingController();
    bool loading = false;
    String? note;
    List<_FriendMessage> results = [];
    final laptop = LaptopScope.of(context);
    Widget search(BuildContext ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<void> runSearch() async {
            final q = controller.text.trim();
            if (q.isEmpty) return;
            setModalState(() {
              loading = true;
              note = null;
            });
            try {
              final resp = await http.get(
                Uri.parse(
                  '$_kBaseUrl/api/friends/${widget.friendshipId}/messages/search?q=${Uri.encodeComponent(q)}',
                ),
                headers: {'Authorization': 'Bearer $_token'},
              );
              if (resp.statusCode == 200) {
                final data = jsonDecode(resp.body) as Map<String, dynamic>;
                final raw = (data['results'] as List<dynamic>?) ?? [];
                results = raw
                    .map(
                      (j) => _FriendMessage.fromJson(
                        j as Map<String, dynamic>,
                        _userId,
                      ),
                    )
                    .toList();
                note = 'No messages with "$q".';
              } else {
                note = 'Could not search. Please try again.';
              }
            } catch (_) {
              note = 'Could not search. Check your connection.';
            } finally {
              if (ctx.mounted) setModalState(() => loading = false);
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => runSearch(),
                          style: TextStyle(color: context.mdPrimaryText),
                          decoration: const InputDecoration(
                            hintText: 'Search messages',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: runSearch,
                        icon: const Icon(Icons.search),
                        tooltip: 'Search',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (loading)
                    const LoadingShapes(rows: 2)
                  else if (results.isEmpty)
                    Text(
                      note ?? 'Search for a word from this chat.',
                      style: TextStyle(color: context.mdMutedText),
                    )
                  else
                    SizedBox(
                      height: 260,
                      child: ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (_, index) {
                          final message = results[index];
                          return ListTile(
                            title: Text(
                              message.isUnsent
                                  ? 'Message unsent'
                                  : message.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(_formatTime(message.createdAt)),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              final indexInChat = _messages.indexWhere(
                                (m) => m.id == message.id,
                              );
                              if (indexInChat != -1) {
                                setState(() {
                                  _highlightedMessageId = message.id;
                                });
                                final listIndex = _listIndexForMessageId(
                                  message.id,
                                );
                                _scrollToIndex(listIndex);
                                Future.delayed(const Duration(seconds: 3), () {
                                  if (!mounted) return;
                                  if (_highlightedMessageId == message.id) {
                                    setState(() {
                                      _highlightedMessageId = null;
                                    });
                                  }
                                });
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    }

    await (laptop
        ? showGlassDialog<void>(
            context: context,
            builder: (ctx) => Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: search(ctx),
              ),
            ),
          )
        : showGlassSheet<void>(context: context, builder: search));
  }

  void _scrollToIndex(int index) {
    if (!_scrollController.hasClients) return;
    final offset = index * 72.0;
    _scrollController.animateTo(
      offset.clamp(0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  int _listIndexForMessageId(String messageId) {
    final items = _buildChatItems();
    final index = items.indexWhere((item) => item.message?.id == messageId);
    return index == -1 ? 0 : index;
  }

  void _showMessageActions(_FriendMessage message) {
    showGlassSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete for me'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _deleteMessage(message);
                },
              ),
              if (message.isMine && !message.isUnsent && !message.pending)
                ListTile(
                  leading: const Icon(Icons.undo),
                  title: const Text('Unsend'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _unsendMessage(message);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  /// Keeps the newest message in view when the panel changes size, unless
  /// someone has scrolled up to read.
  bool _followNewest(Notification notification) {
    if (notification is ScrollUpdateNotification) {
      _atNewest = notification.metrics.extentAfter < 24;
    } else if (notification is ScrollMetricsNotification &&
        _atNewest &&
        notification.metrics.extentAfter > 0) {
      _scrollToBottom();
    }
    return false;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 40,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  void _handleRealtimeNotification(Map<String, dynamic> payload) {
    if (!mounted) return;
    final type = payload['type']?.toString();
    if (type != 'friend_message') return;
    final friendshipId = payload['friendshipId']?.toString();
    if (friendshipId != widget.friendshipId) return;
    if (_loading) return;
    _loadHistory();
  }

  List<_ChatListItem> _buildChatItems() {
    final items = <_ChatListItem>[];
    DateTime? lastDate;
    for (final message in _messages) {
      final date = DateTime(
        message.createdAt.year,
        message.createdAt.month,
        message.createdAt.day,
      );
      if (lastDate == null || !_isSameDay(lastDate, date)) {
        items.add(_ChatListItem.date(date));
        lastDate = date;
      }
      items.add(_ChatListItem.message(message));
    }
    return items;
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _formatDateHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    if (_isSameDay(date, today)) return 'Today';
    if (_isSameDay(date, yesterday)) return 'Yesterday';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  void _handleInputChanged(String value) {
    if (_token == null) return;
    if (value.trim().isEmpty) {
      _stopTyping();
      return;
    }
    if (!_isTyping) {
      _isTyping = true;
      _emitTyping(true);
    }
    _startTypingKeepalive();
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(milliseconds: 1600), _stopTyping);
  }

  void _startTypingKeepalive() {
    _typingPingTimer?.cancel();
    _typingPingTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!_isTyping) {
        timer.cancel();
        return;
      }
      _emitTyping(true);
    });
  }

  void _emitTyping(bool isTyping) {
    _socket?.emit('friends:typing', {
      'friendshipId': widget.friendshipId,
      'isTyping': isTyping,
    });
  }

  void _stopTyping() {
    if (!_isTyping) return;
    _isTyping = false;
    _typingTimer?.cancel();
    _typingPingTimer?.cancel();
    _emitTyping(false);
  }

  ImageProvider<Object>? _cachedAvatarImage(String? source) {
    final trimmed = source?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final cached = _avatarImageCache[trimmed];
    if (cached != null) {
      return cached;
    }
    final created = avatarImageProvider(trimmed);
    if (created != null) {
      _avatarImageCache[trimmed] = created;
    }
    return created;
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final suffix = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$m $suffix';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSub?.cancel();
    _typingTimer?.cancel();
    _typingPingTimer?.cancel();
    _friendTypingTimer?.cancel();
    _pollTimer?.cancel();
    _stopTyping();
    _demoRoomSub?.cancel();
    _socket?.emit('friends:leave', {'friendshipId': widget.friendshipId});
    _socket?.dispose();
    _input.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String? _deriveUserIdFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final normalizedPayload = base64Url.normalize(parts[1]);
      final decodedPayload = utf8.decode(base64Url.decode(normalizedPayload));
      final payload = jsonDecode(decodedPayload);
      if (payload is! Map<String, dynamic>) return null;
      final candidate = payload['userId'] ?? payload['id'] ?? payload['_id'];
      if (candidate == null) return null;
      final userId = candidate.toString();
      return userId.isEmpty ? null : userId;
    } catch (_) {
      return null;
    }
  }

  Future<void> _onMenuAction(_ChatMenuAction action) async {
    switch (action) {
      case _ChatMenuAction.search:
        await _openSearch();
      case _ChatMenuAction.clearChat:
        final confirmed = await showGlassDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Clear chat?'),
            content: const Text('This clears the chat only for you.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Clear'),
              ),
            ],
          ),
        );
        if (confirmed == true) await _clearChat();
    }
  }

  Future<void> _openForumPost(String postId) async {
    if (!mounted) return;
    if (LaptopScope.of(context)) {
      LaptopNav.instance.openPost(postId);
      return;
    }
    unawaited(
      Navigator.of(context).push(
        FadeSlideRoute(
          page: ForumsScreen(
            userName: _userName,
            companionId: _companionId,
            companionName: _companionName,
            initialPostId: postId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ChatLaptop(chat: this);
  }
}

class _FriendMessage {
  final String id;
  final String text;
  final DateTime createdAt;
  final bool isMine;
  final bool pending;
  final bool isUnsent;

  _FriendMessage({
    required this.id,
    required this.text,
    required this.createdAt,
    required this.isMine,
    this.pending = false,
    this.isUnsent = false,
  });

  factory _FriendMessage.fromJson(Map<String, dynamic> json, String? viewerId) {
    final createdRaw = json['createdAt'];
    final createdAt = createdRaw is String
        ? DateTime.parse(createdRaw).toLocal()
        : DateTime.fromMillisecondsSinceEpoch(createdRaw as int).toLocal();
    final sender = json['sender']?.toString();
    final rawId = json['id'] ?? json['_id'];
    final unsentAt = json['unsentAt'];
    final isUnsent = unsentAt is String
        ? unsentAt.isNotEmpty
        : unsentAt != null;
    final text = (json['text'] ?? '').toString();
    return _FriendMessage(
      id: rawId != null
          ? rawId.toString()
          : 'remote-${DateTime.now().millisecondsSinceEpoch}',
      text: text,
      createdAt: createdAt,
      isMine: sender != null && sender == viewerId,
      isUnsent: isUnsent,
    );
  }
}

class _ChatListItem {
  final _FriendMessage? message;
  final DateTime? date;

  const _ChatListItem._({this.message, this.date});

  factory _ChatListItem.message(_FriendMessage message) {
    return _ChatListItem._(message: message);
  }

  factory _ChatListItem.date(DateTime date) {
    return _ChatListItem._(date: date);
  }

  bool get isDate => date != null;
}
