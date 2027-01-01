import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/avatar_utils.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../../widgets/phone_header.dart';
import '../../widgets/user_profile_popup.dart';
import '../forums/forums_screen.dart';

class UserDiscoveryScreen extends StatefulWidget {
  const UserDiscoveryScreen({super.key, this.onClose, this.onRequested});

  /// Closes it when it sits beside the list of buddies.
  final VoidCallback? onClose;
  final VoidCallback? onRequested;

  @override
  State<UserDiscoveryScreen> createState() => _UserDiscoveryScreenState();
}

class _UserDiscoveryScreenState extends State<UserDiscoveryScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _authToken = '';
  String _userName = '';
  int _companionId = 1;
  String _companionName = 'Companion';
  bool _loading = false;
  bool _loadingSuggested = false;
  bool _hasSearched = false;
  List<Map<String, dynamic>> _results = [];
  List<Map<String, dynamic>> _suggested = [];

  @override
  void initState() {
    super.initState();
    _init();
    _searchController.addListener(_onSearchChanged);
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _authToken = await SessionStore.instance.readToken() ?? '';
    _userName = prefs.getString('user_name') ?? '';
    _companionId = prefs.getInt('companion_id') ?? 1;
    _companionName = prefs.getString('companion_name') ?? 'Companion';
    await _loadSuggested();
  }

  Future<void> _loadSuggested() async {
    if (_authToken.isEmpty) return;
    setState(() => _loadingSuggested = true);
    try {
      final usersFuture = AuthService.instance.getSuggestedUsers(
        authToken: _authToken,
        limit: 12,
      );
      final connectedFuture = AuthService.instance.getConnectedUserIds(
        authToken: _authToken,
      );

      final users = await usersFuture;
      Set<String> connectedIds = const {};
      try {
        connectedIds = await connectedFuture;
      } catch (_) {
        // If connected user fetch fails, keep suggestions usable.
      }

      if (!mounted) return;
      setState(() {
        _suggested = users.where((user) {
          final id = user['id']?.toString() ?? '';
          final name = user['name']?.toString() ?? '';
          if (id.isEmpty || connectedIds.contains(id)) return false;
          return name.isNotEmpty;
        }).toList();
      });
    } catch (_) {
      // Keep UI usable even if suggestions fail.
    } finally {
      if (mounted) {
        setState(() => _loadingSuggested = false);
      }
    }
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _search(_searchController.text.trim());
    });
  }

  Future<void> _search(String query) async {
    if (!mounted) return;
    if (query.length < 2) {
      setState(() {
        _hasSearched = false;
        _results = [];
        _loading = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _hasSearched = true;
    });

    try {
      final results = await AuthService.instance.searchUsers(
        query: query,
        authToken: _authToken,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _results = results;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Search failed: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendFriendRequest(String userId) async {
    try {
      await AuthService.instance.sendFriendRequest(
        authToken: _authToken,
        userId: userId,
      );
      widget.onRequested?.call();
      if (!mounted) return;
      setState(() {
        _suggested.removeWhere((user) => user['id']?.toString() == userId);
        _results.removeWhere((user) => user['id']?.toString() == userId);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Friend request sent!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not start request: $e')));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openProfile(String userId) async {
    final selectedPostId = await showUserProfilePopup(context, userId: userId);
    if (!mounted || selectedPostId == null) return;
    if (LaptopScope.of(context)) {
      LaptopNav.instance.openPost(selectedPostId);
      return;
    }
    unawaited(
      Navigator.of(context).push(
        FadeSlideRoute(
          page: ForumsScreen(
            userName: _userName,
            companionId: _companionId,
            companionName: _companionName,
            initialPostId: selectedPostId,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onClose = widget.onClose;
    if (onClose == null) {
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: PhoneHeader(title: 'Find friends', bottom: _buildSearch()),
        body: Builder(
          builder: (context) => ListView(
            padding: phonePagePadding(context),
            children: _buildPeople(context),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Find friends',
                    style: laptopStrong(context).copyWith(fontSize: 18),
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 16),
            child: _buildSearch(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
              children: _buildPeople(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearch() => TextField(
    controller: _searchController,
    textInputAction: TextInputAction.search,
    onSubmitted: _search,
    decoration: InputDecoration(
      hintText: 'Search by name or full email',
      filled: true,
      fillColor: context.mdSurface,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: _loading
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : _searchController.text.isEmpty
          ? null
          : IconButton(
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _results = [];
                  _hasSearched = false;
                });
                _loadSuggested();
              },
              icon: const Icon(Icons.clear),
              tooltip: 'Clear search',
            ),
    ),
  );

  List<Widget> _buildPeople(BuildContext context) {
    final people = _hasSearched ? _results : _suggested;
    final loading = _hasSearched ? _loading : _loadingSuggested;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
        child: LaptopHeading(
          _hasSearched ? 'Search results' : 'People you may know',
        ),
      ),
      if (people.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: loading
                ? const CircularProgressIndicator()
                : Text(
                    _hasSearched
                        ? 'Nobody found. Try a full name or email.'
                        : 'No suggestions yet. Search for a friend above.',
                    textAlign: TextAlign.center,
                    style: laptopMuted(context),
                  ),
          ),
        )
      else
        GlassContainer(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, user) in people.indexed) ...[
                if (index > 0) const Divider(height: 1),
                _buildPerson(user),
              ],
            ],
          ),
        ),
    ];
  }

  Widget _buildPerson(Map<String, dynamic> user) {
    final userId = user['id']?.toString() ?? '';
    final name = user['name']?.toString() ?? 'User';
    final bio = user['bio']?.toString() ?? '';
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      leading: BuddyAvatar(
        name: name,
        image: avatarImageProvider(user['avatarUrl'] as String?),
      ),
      title: Text(name),
      subtitle: bio.isEmpty
          ? null
          : Text(bio, maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: userId.isEmpty ? null : () => _openProfile(userId),
      trailing: IconButton(
        onPressed: userId.isEmpty ? null : () => _sendFriendRequest(userId),
        tooltip: 'Send a request',
        icon: const Icon(Icons.person_add_alt_outlined, size: 20),
      ),
    );
  }
}
