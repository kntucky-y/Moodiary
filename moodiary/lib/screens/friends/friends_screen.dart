import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_detail.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/inbox.dart';
import '../../services/realtime_notifications.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/avatar_utils.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/phone_header.dart';
import '../../widgets/user_profile_popup.dart';
import '../app_shell.dart';
import '../forums/forums_screen.dart';
import 'friend_chat_screen.dart';
import 'user_discovery_screen.dart';

part 'friends_laptop.dart';

const _kBaseUrl = kBackendBaseUrl;
const _kFriendsCacheKey = 'friends_cache_v1';

class FriendsScreen extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;

  const FriendsScreen({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
  });

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with LaptopDetail<FriendsScreen> {
  bool _loading = true;
  String? _token;
  late String _currentUserName;
  List<_FriendSummary> _friends = [];
  List<_FriendRequest> _incoming = [];
  List<_FriendRequest> _outgoing = [];
  StreamSubscription<Map<String, dynamic>>? _notificationSub;
  // What is open: one buddy's chat, or Find friends.
  String? _openBuddyId;
  bool _findingFriends = false;

  _FriendSummary? get _openBuddy =>
      _friends.where((friend) => friend.id == _openBuddyId).firstOrNull;

  @override
  MoodiaryTab get section => MoodiaryTab.buddies;

  @override
  Widget? get detailPage {
    if (_findingFriends) return const UserDiscoveryScreen();
    final buddy = _openBuddy;
    return buddy == null ? null : _chatWith(buddy);
  }

  @override
  void detailClosed() => _open();

  @override
  bool backFromDetail() {
    if (!_findingFriends && _openBuddy == null) return false;
    _open();
    return true;
  }

  void _open({String? buddyId, bool findFriends = false}) {
    setState(() {
      _openBuddyId = buddyId;
      _findingFriends = findFriends;
    });
    final nav = LaptopNav.instance;
    for (final chat in {nav.openBuddyId, buddyId}.nonNulls) {
      Inbox.instance.readChat(chat);
    }
    nav.openBuddyId = buddyId;
    syncDetail();
  }

  /// Opens the chat another section asked for, once the buddies are here.
  Future<void> _openRequestedChat() async {
    final request = LaptopNav.instance.chatToOpen;
    final chat = request.value;
    if (chat == null || _token == null || _loading) return;
    request.value = null;
    bool isBuddy() => _friends.any((friend) => friend.id == chat);
    // Someone new may not be in the list yet.
    if (!isBuddy()) await _loadFriends();
    if (!mounted) return;
    if (isBuddy()) {
      _open(buddyId: chat);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are not buddies anymore.')),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final chat = _openBuddyId;
    if (chat != null && Visibility.of(context)) Inbox.instance.readChat(chat);
  }

  @override
  void initState() {
    super.initState();
    LaptopNav.instance.openBuddyId = null;
    LaptopNav.instance.chatToOpen.addListener(_openRequestedChat);
    _currentUserName = widget.userName;
    _notificationSub = RealtimeNotifications.instance.stream.listen(
      _handleNotification,
    );
    _init();
  }

  @override
  void dispose() {
    _notificationSub?.cancel();
    LaptopNav.instance.chatToOpen.removeListener(_openRequestedChat);
    super.dispose();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = await SessionStore.instance.readToken();
    final latestName = prefs.getString('user_name')?.trim();
    if (latestName != null && latestName.isNotEmpty) {
      _currentUserName = latestName;
    }
    await RealtimeNotifications.instance.ensureConnected(token: _token);
    await _loadCachedFriends();
    await _loadFriends();
    if (mounted) await _openRequestedChat();
  }

  Future<void> _loadCachedFriends() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCache = prefs.getString(_kFriendsCacheKey);
    if (rawCache == null || rawCache.isEmpty || !mounted) return;
    try {
      final decoded = jsonDecode(rawCache) as Map<String, dynamic>;
      final friends = (decoded['friends'] as List<dynamic>? ?? const [])
          .map((j) => _FriendSummary.fromJson(j as Map<String, dynamic>))
          .toList();
      final incoming = (decoded['incoming'] as List<dynamic>? ?? const [])
          .map(
            (j) => _FriendRequest.fromJson(
              j as Map<String, dynamic>,
              incoming: true,
            ),
          )
          .toList();
      final outgoing = (decoded['outgoing'] as List<dynamic>? ?? const [])
          .map(
            (j) => _FriendRequest.fromJson(
              j as Map<String, dynamic>,
              incoming: false,
            ),
          )
          .toList();
      final hadCachedFriends =
          (decoded['friends'] as List<dynamic>? ?? const []).isNotEmpty;
      final looksCorrupted =
          hadCachedFriends &&
          friends.every(
            (f) =>
                f.friendUserId.isEmpty &&
                f.name == 'Friend' &&
                (f.avatarUrl == null || f.avatarUrl!.isEmpty),
          );
      if (looksCorrupted) {
        await prefs.remove(_kFriendsCacheKey);
        return;
      }
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _outgoing = outgoing;
        _loading = friends.isEmpty && incoming.isEmpty && outgoing.isEmpty;
      });
    } catch (_) {
      // Ignore malformed cache and fall through to network fetch.
    }
  }

  Future<void> _saveFriendsCache() async {
    Inbox.instance.requests.value = _incoming.length;
    final prefs = await SharedPreferences.getInstance();
    final cache = {
      'friends': _friends
          .map(
            (friend) => {
              'id': friend.id,
              'friend': {
                'id': friend.friendUserId,
                'name': friend.name,
                'avatarUrl': friend.avatarUrl,
              },
              'currentMood': {
                'label': friend.currentMoodLabel,
                'asset': friend.currentMoodAsset,
              },
              'relationship': {
                'role': friend.relationshipRole,
                'partnerStatus': friend.partnerStatus,
              },
              'lastMessage': friend.lastMessage == null
                  ? null
                  : {
                      'text': friend.lastMessage,
                      'createdAt': friend.lastMessageAt?.toIso8601String(),
                    },
            },
          )
          .toList(),
      'incoming': _incoming
          .map(
            (request) => {
              'id': request.id,
              'friend': {'name': request.name},
            },
          )
          .toList(),
      'outgoing': _outgoing
          .map(
            (request) => {
              'id': request.id,
              'friend': {'name': request.name},
            },
          )
          .toList(),
    };
    await prefs.setString(_kFriendsCacheKey, jsonEncode(cache));
  }

  void _handleNotification(Map<String, dynamic> payload) {
    if (!mounted) return;
    final type = payload['type'];
    if (type == 'friend_removed') {
      final friendshipId = payload['friendshipId']?.toString();
      final targetUserId = payload['targetUserId']?.toString();
      if (friendshipId == null && targetUserId == null) return;
      setState(() {
        _friends.removeWhere(
          (f) => f.id == friendshipId || f.friendUserId == targetUserId,
        );
      });
      return;
    }

    if (type == 'friend_request' || type == 'friend_accepted') {
      _loadFriends();
      return;
    }

    if (type == 'friend_message') {
      final friendshipId = payload['friendshipId']?.toString();
      if (friendshipId == null) return;
      final index = _friends.indexWhere((f) => f.id == friendshipId);
      if (index == -1) return;
      final text = payload['text'] as String?;
      final createdRaw = payload['createdAt'];
      DateTime? createdAt;
      if (createdRaw is String) {
        createdAt = DateTime.tryParse(createdRaw)?.toLocal();
      } else if (createdRaw is int) {
        createdAt = DateTime.fromMillisecondsSinceEpoch(createdRaw).toLocal();
      }
      if (text == null && createdAt == null) return;
      setState(() {
        final friend = _friends[index];
        _friends[index] = friend.copyWith(
          lastMessage: text ?? friend.lastMessage,
          lastMessageAt: createdAt ?? friend.lastMessageAt,
        );
      });
    }
  }

  Future<void> _loadFriends() async {
    if (_token == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final resp = await http
          .get(
            Uri.parse('$_kBaseUrl/api/friends'),
            headers: {'Authorization': 'Bearer $_token'},
          )
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final friends = (data['friends'] as List<dynamic>)
            .map((j) => _FriendSummary.fromJson(j as Map<String, dynamic>))
            .toList();
        final pending = data['pending'] as Map<String, dynamic>? ?? {};
        final incoming = (pending['incoming'] as List<dynamic>? ?? [])
            .map(
              (j) => _FriendRequest.fromJson(
                j as Map<String, dynamic>,
                incoming: true,
              ),
            )
            .toList();
        final outgoing = (pending['outgoing'] as List<dynamic>? ?? [])
            .map(
              (j) => _FriendRequest.fromJson(
                j as Map<String, dynamic>,
                incoming: false,
              ),
            )
            .toList();
        setState(() {
          _friends = friends;
          _incoming = incoming;
          _outgoing = outgoing;
          _loading = false;
        });
        await _saveFriendsCache();
      } else {
        setState(() => _loading = false);
      }
    } on TimeoutException {
      setState(() => _loading = false);
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _acceptRequest(String id) async {
    if (_token == null) return;
    final resp = await http.post(
      Uri.parse('$_kBaseUrl/api/friends/$id/accept'),
      headers: {'Authorization': 'Bearer $_token'},
    );
    if (resp.statusCode == 200) {
      if (!mounted) return;
      setState(() {
        _incoming.removeWhere((request) => request.id == id);
      });
      await _loadFriends();
    } else {
      final message = _responseErrorMessage(resp, fallback: 'Unable to accept');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _rejectRequest(String id) async {
    if (_token == null) return;
    final resp = await http.post(
      Uri.parse('$_kBaseUrl/api/friends/$id/reject'),
      headers: {'Authorization': 'Bearer $_token'},
    );
    if (resp.statusCode == 200) {
      if (!mounted) return;
      setState(() {
        _incoming.removeWhere((request) => request.id == id);
        _outgoing.removeWhere((request) => request.id == id);
      });
      await _saveFriendsCache();
      await _loadFriends();
    } else {
      final message = _responseErrorMessage(
        resp,
        fallback: 'Unable to update request',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _unfriend(String friendshipId) async {
    if (_token == null) return;
    try {
      final resp = await http.delete(
        Uri.parse('$_kBaseUrl/api/friends/$friendshipId'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (resp.statusCode == 200) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Friend removed.')));
        setState(() {
          _friends.removeWhere((friend) => friend.id == friendshipId);
        });
        await _saveFriendsCache();
      } else {
        final message = _responseErrorMessage(
          resp,
          fallback: 'Unable to remove friend',
        );
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not remove friend right now. Please try again.'),
        ),
      );
    }
  }

  Future<void> _confirmUnfriend(_FriendSummary friend) async {
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove friend?'),
        content: Text(
          'Unfriending ${friend.name} will delete your chat history. You can always reconnect later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: context.mdDanger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _unfriend(friend.id);
    }
  }

  Future<void> _updateRelationship({
    required _FriendSummary friend,
    required String endpoint,
    required String successMessage,
  }) async {
    if (_token == null) return;
    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/friends/${friend.id}/partner/$endpoint'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final relationship =
            data['relationship'] as Map<String, dynamic>? ?? const {};
        final role = (relationship['role'] as String?) ?? 'friend';
        final partnerStatus =
            (relationship['partnerStatus'] as String?) ?? 'none';
        if (!mounted) return;
        setState(() {
          final index = _friends.indexWhere((f) => f.id == friend.id);
          if (index == -1) return;
          _friends[index] = _friends[index].copyWith(
            relationshipRole: role,
            partnerStatus: partnerStatus,
          );
        });
        await _saveFriendsCache();
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(successMessage)));
        return;
      }
      final message = _responseErrorMessage(
        resp,
        fallback: 'Unable to update relationship',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update relationship right now.'),
        ),
      );
    }
  }

  Future<void> _requestPartner(_FriendSummary friend) async {
    await _updateRelationship(
      friend: friend,
      endpoint: 'request',
      successMessage: 'Partner request sent.',
    );
  }

  Future<void> _acceptPartner(_FriendSummary friend) async {
    await _updateRelationship(
      friend: friend,
      endpoint: 'accept',
      successMessage: 'You are now partners.',
    );
  }

  Future<void> _declinePartner(_FriendSummary friend) async {
    await _updateRelationship(
      friend: friend,
      endpoint: 'decline',
      successMessage: 'Partner request declined.',
    );
  }

  Future<void> _removePartner(_FriendSummary friend) async {
    await _updateRelationship(
      friend: friend,
      endpoint: 'remove',
      successMessage: 'Relationship set to friend.',
    );
  }

  String _responseErrorMessage(http.Response resp, {required String fallback}) {
    if (resp.body.isEmpty) {
      return '$fallback (${resp.statusCode})';
    }
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        final value = decoded['error'] ?? decoded['message'];
        if (value is String && value.trim().isNotEmpty) {
          return value;
        }
      }
    } catch (_) {
      // Ignore parsing issues and fall back to generic copy.
    }
    return '$fallback (${resp.statusCode})';
  }

  void _openAddFriendSheet() => _open(findFriends: true);

  void _openChat(_FriendSummary friend) {
    final token = _token;
    if (token == null || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chat is not available right now.')),
      );
      return;
    }
    _open(buddyId: friend.id);
  }

  /// [onClose] is set when the chat sits beside the list.
  Widget _chatWith(_FriendSummary friend, {VoidCallback? onClose}) =>
      FriendChatScreen(
        key: ValueKey(friend.id),
        friendshipId: friend.id,
        friendUserId: friend.friendUserId,
        friendName: friend.name,
        friendAvatarUrl: friend.avatarUrl,
        friendMoodLabel: friend.currentMoodLabel,
        friendMoodAsset: friend.currentMoodAsset,
        authToken: _token ?? '',
        userName: _currentUserName,
        companionId: widget.companionId,
        companionName: widget.companionName,
        onClose: onClose,
      );

  Future<void> _openFriendProfile(_FriendSummary friend) async {
    final selectedPostId = await showUserProfilePopup(
      context,
      userId: friend.friendUserId,
    );
    if (selectedPostId == null || !mounted) return;
    if (LaptopScope.of(context)) {
      LaptopNav.instance.openPost(selectedPostId);
      return;
    }
    unawaited(
      Navigator.of(context).push(
        FadeSlideRoute(
          page: ForumsScreen(
            userName: _currentUserName,
            companionId: widget.companionId,
            companionName: widget.companionName,
            initialPostId: selectedPostId,
          ),
        ),
      ),
    );
  }

  Future<void> _doFriendAction(_FriendSummary friend, String action) async {
    if (action == 'unfriend') {
      await _confirmUnfriend(friend);
    } else if (action == 'profile') {
      await _openFriendProfile(friend);
    } else if (action == 'chat') {
      _openChat(friend);
    } else if (action == 'partner_request') {
      await _requestPartner(friend);
    } else if (action == 'partner_accept') {
      await _acceptPartner(friend);
    } else if (action == 'partner_decline') {
      await _declinePartner(friend);
    } else if (action == 'partner_remove') {
      await _removePartner(friend);
    } else if (action == 'partner_pending') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waiting for your friend to decide.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _BuddiesLaptop(page: this);
    return _BuddiesPhone(page: this);
  }
}

class _FriendSummary {
  final String id;
  final String friendUserId;
  final String name;
  final String? avatarUrl;
  final String relationshipRole;
  final String partnerStatus;
  final String? currentMoodLabel;
  final String? currentMoodAsset;
  final String? lastMessage;
  final DateTime? lastMessageAt;

  _FriendSummary({
    required this.id,
    required this.friendUserId,
    required this.name,
    this.avatarUrl,
    this.relationshipRole = 'friend',
    this.partnerStatus = 'none',
    this.currentMoodLabel,
    this.currentMoodAsset,
    this.lastMessage,
    this.lastMessageAt,
  });

  factory _FriendSummary.fromJson(Map<String, dynamic> json) {
    final last = json['lastMessage'] as Map<String, dynamic>?;
    final friend = json['friend'] as Map<String, dynamic>? ?? {};
    final mood = json['currentMood'] as Map<String, dynamic>?;
    final relationship = json['relationship'] as Map<String, dynamic>?;
    final rawLastCreatedAt = last?['createdAt'];
    DateTime? parsedLastMessageAt;
    if (rawLastCreatedAt is String && rawLastCreatedAt.isNotEmpty) {
      parsedLastMessageAt = DateTime.tryParse(rawLastCreatedAt)?.toLocal();
    }
    return _FriendSummary(
      id: json['id'].toString(),
      friendUserId: friend['id']?.toString() ?? friend['_id']?.toString() ?? '',
      name:
          (friend['name'] as String?) ?? (json['name'] as String?) ?? 'Friend',
      avatarUrl:
          (friend['avatarUrl'] as String?) ?? (json['avatarUrl'] as String?),
      relationshipRole:
          (relationship?['role'] as String?) ??
          (json['relationshipRole'] as String?) ??
          'friend',
      partnerStatus:
          (relationship?['partnerStatus'] as String?) ??
          (json['partnerStatus'] as String?) ??
          'none',
      currentMoodLabel: mood?['label'] as String?,
      currentMoodAsset: mood?['asset'] as String?,
      lastMessage: last != null ? last['text'] as String? : null,
      lastMessageAt: parsedLastMessageAt,
    );
  }

  _FriendSummary copyWith({
    String? name,
    String? avatarUrl,
    String? relationshipRole,
    String? partnerStatus,
    String? currentMoodLabel,
    String? currentMoodAsset,
    String? lastMessage,
    DateTime? lastMessageAt,
  }) {
    return _FriendSummary(
      id: id,
      friendUserId: friendUserId,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      relationshipRole: relationshipRole ?? this.relationshipRole,
      partnerStatus: partnerStatus ?? this.partnerStatus,
      currentMoodLabel: currentMoodLabel ?? this.currentMoodLabel,
      currentMoodAsset: currentMoodAsset ?? this.currentMoodAsset,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    );
  }
}

class _FriendRequest {
  final String id;
  final String name;
  final bool incoming;

  _FriendRequest({
    required this.id,
    required this.name,
    required this.incoming,
  });

  factory _FriendRequest.fromJson(
    Map<String, dynamic> json, {
    required bool incoming,
  }) {
    final friend = json['friend'] as Map<String, dynamic>? ?? {};
    return _FriendRequest(
      id: json['id'].toString(),
      name:
          (friend['name'] as String?) ?? (json['name'] as String?) ?? 'Friend',
      incoming: incoming,
    );
  }
}
