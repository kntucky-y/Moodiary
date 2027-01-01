import 'dart:async';

import 'package:flutter/material.dart';

import '../laptop/laptop_page.dart';
import '../laptop/laptop_split.dart';
import '../laptop/laptop_widgets.dart';
import '../services/auth_service.dart';
import '../services/realtime_notifications.dart';
import '../services/session_store.dart';
import '../theme/moodiary_colors.dart';
import '../utils/avatar_utils.dart';
import 'glass.dart';
import 'streak_flame.dart';

Future<String?> showUserProfilePopup(
  BuildContext context, {
  required String userId,
}) async {
  return showGlassDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (context) => _UserProfilePopup(userId: userId),
  );
}

class _UserProfilePopup extends StatelessWidget {
  final String userId;

  const _UserProfilePopup({required this.userId});

  String _formatDate(DateTime dateTime) {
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
    return '${dateTime.day.toString().padLeft(2, '0')} ${months[dateTime.month - 1]} ${dateTime.year}';
  }

  String _excerpt(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= 110) return compact;
    return '${compact.substring(0, 107)}...';
  }

  Future<Map<String, dynamic>> _loadProfile() async {
    final token = await SessionStore.instance.readToken() ?? '';
    return AuthService.instance.getUserProfile(
      userId: userId,
      authToken: token.isEmpty ? null : token,
    );
  }

  Future<void> _reportUser(BuildContext context, String displayName) async {
    final selfUserId = await SessionStore.instance.readUserId() ?? '';
    final token = await SessionStore.instance.readToken() ?? '';
    if (selfUserId.isEmpty || token.isEmpty || selfUserId == userId) {
      return;
    }

    if (!context.mounted) return;
    final report = await showGlassSheet<_ReportDraft>(
      context: context,
      builder: (sheetContext) => _ReportUserSheet(userName: displayName),
    );

    if (!context.mounted || report == null) return;

    try {
      await AuthService.instance.reportUser(
        authToken: token,
        targetUserId: userId,
        reason: report.reason,
        details: report.details,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Report sent')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not submit report: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _UserProfilePopupBody(
      userId: userId,
      loadProfile: _loadProfile,
      formatDate: _formatDate,
      excerpt: _excerpt,
      reportUser: _reportUser,
    );
  }
}

class _UserProfilePopupBody extends StatefulWidget {
  final String userId;
  final Future<Map<String, dynamic>> Function() loadProfile;
  final String Function(DateTime dateTime) formatDate;
  final String Function(String text) excerpt;
  final Future<void> Function(BuildContext context, String displayName)
  reportUser;

  const _UserProfilePopupBody({
    required this.userId,
    required this.loadProfile,
    required this.formatDate,
    required this.excerpt,
    required this.reportUser,
  });

  @override
  State<_UserProfilePopupBody> createState() => _UserProfilePopupBodyState();
}

class _UserProfilePopupBodyState extends State<_UserProfilePopupBody> {
  late final Future<Map<String, dynamic>> _profileFuture;
  bool _isSelf = true;

  @override
  void initState() {
    super.initState();
    _profileFuture = widget.loadProfile();
    unawaited(_checkSelf());
  }

  Future<void> _checkSelf() async {
    final selfId = await SessionStore.instance.readUserId();
    if (mounted) setState(() => _isSelf = selfId == widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 440, maxHeight: 700),
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 240,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: snapshot.hasError
                ? _buildError(context, snapshot.error!)
                : _buildProfile(context, snapshot.data ?? const {}),
          );
        },
      ),
    );
  }

  Widget _buildError(BuildContext context, Object error) {
    final text = error.toString().toLowerCase();
    final isPrivate =
        text.contains('private profile') || text.contains('profile is private');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isPrivate ? Icons.lock_outline_rounded : Icons.person_off_outlined,
          size: 32,
          color: context.mdMutedText,
        ),
        const SizedBox(height: 12),
        LaptopHeading(
          isPrivate ? 'This profile is private' : 'The profile could not load',
        ),
        const SizedBox(height: 4),
        Text(
          isPrivate
              ? 'Only they can see it.'
              : 'Check your connection and open it again.',
          style: laptopMuted(context),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildProfile(BuildContext context, Map<String, dynamic> payload) {
    final user = payload['user'] as Map<String, dynamic>? ?? const {};
    final mood = payload['currentMood'] as Map<String, dynamic>?;
    final streak = (payload['currentStreak'] as num?)?.toInt() ?? 0;
    final mbti = user['mbtiLatestType'] as String? ?? '';
    final partner = payload['partner'] as Map<String, dynamic>?;
    final posts = (payload['publicPosts'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .where((post) => (post['isAnonymous'] as bool?) != true)
        .toList();
    final name = (user['name'] as String?) ?? 'User';
    final email = (user['email'] as String?) ?? '';
    final bio = (user['bio'] as String?) ?? '';
    final joined = DateTime.tryParse('${user['createdAt']}');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 12,
          children: [
            BuddyAvatar(
              name: name,
              image: avatarImageProvider(user['avatarUrl'] as String?),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      name,
                      style: laptopStrong(context).copyWith(fontSize: 18),
                    ),
                  ),
                  if (email.isNotEmpty)
                    Text(email, style: laptopMuted(context)),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(bio.isEmpty ? 'No bio yet.' : bio, style: laptopMuted(context)),
        const SizedBox(height: 16),
        _Facts([
          (
            Drawing(
              asset: (mood?['asset'] as String?) ?? 'assets/okay.png',
              size: 24,
            ),
            mood == null
                ? 'No mood logged yet'
                : 'Feeling ${'${mood['label'] ?? 'Okay'}'.toLowerCase()}',
          ),
          (
            StreakFlame(lit: streak > 0, size: 24),
            streak > 0 ? '$streak-day streak' : 'No streak right now',
          ),
          if (mbti.isNotEmpty)
            (const Icon(Icons.psychology_outlined, size: 20), 'MBTI: $mbti'),
          if (partner != null)
            (
              const Icon(Icons.favorite_outline_rounded, size: 20),
              'Partner: ${(partner['name'] as String?) ?? 'Partner'}',
            ),
          if (joined != null)
            (
              const Icon(Icons.calendar_today_outlined, size: 20),
              'Joined ${widget.formatDate(joined.toLocal())}',
            ),
        ]),
        if (posts.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 24, 4, 12),
            child: LaptopHeading('Posts'),
          ),
          GlassContainer(
            tint: context.mdSoftFill,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (index, post) in posts.indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  ListTile(
                    title: Text(
                      (post['title'] as String?) ?? 'Untitled post',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      widget.excerpt((post['content'] as String?) ?? ''),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        Navigator.of(context).pop(post['id'] as String),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (!_isSelf) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 4,
            children: [
              _MuteToggleButton(targetUserId: widget.userId),
              _BlockToggleButton(targetUserId: widget.userId),
              IconButton(
                onPressed: () => widget.reportUser(context, name),
                tooltip: 'Report $name',
                color: context.mdDanger,
                icon: const Icon(Icons.flag_outlined),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Short facts about someone, each with its icon.
class _Facts extends StatelessWidget {
  const _Facts(this.facts);

  final List<(Widget, String)> facts;

  @override
  Widget build(BuildContext context) => GlassContainer(
    // The dialog is glass already.
    tint: context.mdSoftFill,
    child: Column(
      spacing: 12,
      children: [
        for (final (icon, text) in facts)
          Row(
            spacing: 12,
            children: [
              SizedBox(width: 24, child: ExcludeSemantics(child: icon)),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontSize: 14, color: context.mdPrimaryText),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class _ReportDraft {
  final String reason;
  final String details;

  const _ReportDraft({required this.reason, required this.details});
}

class _MuteToggleButton extends StatefulWidget {
  final String targetUserId;

  const _MuteToggleButton({required this.targetUserId});

  @override
  State<_MuteToggleButton> createState() => _MuteToggleButtonState();
}

class _MuteToggleButtonState extends State<_MuteToggleButton> {
  String _selfUserId = '';
  String _authToken = '';
  bool _isMuted = false;
  bool _isFriend = false;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    _selfUserId = await SessionStore.instance.readUserId() ?? '';
    _authToken = await SessionStore.instance.readToken() ?? '';

    if (_selfUserId.isEmpty ||
        _authToken.isEmpty ||
        _selfUserId == widget.targetUserId) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final results = await Future.wait<dynamic>([
        AuthService.instance.getMutedUsers(
          userId: _selfUserId,
          authToken: _authToken,
        ),
        AuthService.instance
            .getConnectedUserIds(authToken: _authToken)
            .timeout(const Duration(seconds: 6), onTimeout: () => <String>{}),
      ]);
      final muted = results[0] as List<Map<String, dynamic>>;
      final connectedIds = results[1] as Set<String>;

      final isMuted = muted.any(
        (u) => (u['_id'] ?? u['id']).toString() == widget.targetUserId,
      );
      if (!mounted) return;
      setState(() {
        _isMuted = isMuted;
        _isFriend = connectedIds.contains(widget.targetUserId);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _toggleMute() async {
    if (_submitting || _selfUserId.isEmpty || _authToken.isEmpty) return;
    setState(() => _submitting = true);
    try {
      if (_isMuted) {
        await AuthService.instance.unmuteUser(
          userId: _selfUserId,
          authToken: _authToken,
          targetUserId: widget.targetUserId,
        );
      } else {
        await AuthService.instance.muteUser(
          userId: _selfUserId,
          authToken: _authToken,
          targetUserId: widget.targetUserId,
        );
      }
      if (!mounted) return;
      setState(() => _isMuted = !_isMuted);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isMuted ? 'User muted' : 'User unmuted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update mute: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _selfUserId == widget.targetUserId) {
      return const SizedBox.shrink();
    }

    final canToggle = _isMuted || _isFriend;
    return IconButton(
      onPressed: (_submitting || !canToggle) ? null : _toggleMute,
      tooltip: _isMuted
          ? 'Unmute'
          : (_isFriend ? 'Mute' : 'Mute (friends only)'),
      icon: Icon(
        _isMuted ? Icons.volume_up_outlined : Icons.volume_off_outlined,
      ),
    );
  }
}

class _BlockToggleButton extends StatefulWidget {
  final String targetUserId;

  const _BlockToggleButton({required this.targetUserId});

  @override
  State<_BlockToggleButton> createState() => _BlockToggleButtonState();
}

class _BlockToggleButtonState extends State<_BlockToggleButton> {
  String _selfUserId = '';
  String _authToken = '';
  bool _isBlocked = false;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    _selfUserId = await SessionStore.instance.readUserId() ?? '';
    _authToken = await SessionStore.instance.readToken() ?? '';

    if (_selfUserId.isEmpty ||
        _authToken.isEmpty ||
        _selfUserId == widget.targetUserId) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final blocked = await AuthService.instance.getBlockedUsers(
        userId: _selfUserId,
        authToken: _authToken,
      );
      final isBlocked = blocked.any(
        (u) => (u['_id'] ?? u['id']).toString() == widget.targetUserId,
      );
      if (!mounted) return;
      setState(() {
        _isBlocked = isBlocked;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _toggleBlock() async {
    if (_submitting || _selfUserId.isEmpty || _authToken.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final wasBlocked = _isBlocked;
      if (_isBlocked) {
        await AuthService.instance.unblockUser(
          userId: _selfUserId,
          authToken: _authToken,
          targetUserId: widget.targetUserId,
        );
      } else {
        await AuthService.instance.blockUser(
          userId: _selfUserId,
          authToken: _authToken,
          targetUserId: widget.targetUserId,
        );
      }
      if (!mounted) return;
      if (!wasBlocked) {
        RealtimeNotifications.instance.emitLocal({
          'type': 'friend_removed',
          'targetUserId': widget.targetUserId,
        });
      }
      setState(() => _isBlocked = !_isBlocked);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isBlocked ? 'User blocked' : 'User unblocked')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update block: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _selfUserId == widget.targetUserId) {
      return const SizedBox.shrink();
    }
    return IconButton(
      onPressed: _submitting ? null : _toggleBlock,
      tooltip: _isBlocked ? 'Unblock' : 'Block',
      icon: Icon(_isBlocked ? Icons.lock_open_rounded : Icons.block_outlined),
    );
  }
}

class _ReportUserSheet extends StatefulWidget {
  final String userName;

  const _ReportUserSheet({required this.userName});

  @override
  State<_ReportUserSheet> createState() => _ReportUserSheetState();
}

class _ReportUserSheetState extends State<_ReportUserSheet> {
  static const _reasons = <String>[
    'Harassment or bullying',
    'Spam or scam',
    'Hate or abuse',
    'Impersonation',
    'Privacy violation',
    'Other',
  ];

  final _detailsController = TextEditingController();
  String _selectedReason = _reasons.first;

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(
      _ReportDraft(
        reason: _selectedReason,
        details: _detailsController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LaptopHeading('Report ${widget.userName}'),
            Text(
              'Tell us what happened so we can review it.',
              style: laptopMuted(context),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedReason,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: _reasons
                  .map(
                    (reason) =>
                        DropdownMenuItem(value: reason, child: Text(reason)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => _selectedReason = value);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _detailsController,
              minLines: 3,
              maxLines: 5,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Additional details (optional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submit,
                child: const Text('Send report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
