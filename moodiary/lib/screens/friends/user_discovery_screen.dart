import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_split.dart';
import '../../services/auth_service.dart';
import '../../services/session_store.dart';
import '../../utils/avatar_utils.dart';
import '../../utils/transitions.dart';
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

  @override
  Widget build(BuildContext context) {
    final displayList = _hasSearched ? _results : _suggested;
    final onClose = widget.onClose;
    final laptop = onClose != null;

    return Scaffold(
      backgroundColor: laptop ? Colors.transparent : null,
      appBar: laptop
          ? null
          : AppBar(title: const Text('Find Friends'), centerTitle: true),
      body: Column(
        children: [
          if (laptop)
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
            padding: laptop
                ? const EdgeInsets.fromLTRB(32, 16, 32, 16)
                : const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search by name or full email',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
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
              onSubmitted: _search,
            ),
          ),
          Padding(
            padding: laptop
                ? const EdgeInsets.symmetric(horizontal: 32)
                : const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Row(
              children: [
                Text(
                  _hasSearched ? 'Search Results' : 'Suggested Accounts',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _hasSearched && _results.isEmpty && !_loading
                ? const Center(child: Text('No users found.'))
                : _loadingSuggested && !_hasSearched
                ? const Center(child: CircularProgressIndicator())
                : displayList.isEmpty
                ? const Center(child: Text('No suggestions yet.'))
                : ListView.separated(
                    padding: laptop
                        ? const EdgeInsets.fromLTRB(32, 16, 32, 24)
                        : const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: displayList.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final user = displayList[index];
                      final userId = user['id']?.toString() ?? '';
                      final name = user['name']?.toString() ?? 'User';
                      final bio = user['bio']?.toString() ?? '';
                      final avatarUrl = user['avatarUrl'] as String?;

                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundImage: avatarImageProvider(avatarUrl),
                            child: avatarImageProvider(avatarUrl) == null
                                ? Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?',
                                  )
                                : null,
                          ),
                          title: Text(name),
                          subtitle: bio.isEmpty
                              ? null
                              : Text(
                                  bio,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          onTap: userId.isEmpty
                              ? null
                              : () async {
                                  final selectedPostId =
                                      await showUserProfilePopup(
                                        context,
                                        userId: userId,
                                      );
                                  if (!context.mounted ||
                                      selectedPostId == null) {
                                    return;
                                  }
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
                                },
                          trailing: laptop
                              ? IconButton(
                                  onPressed: userId.isEmpty
                                      ? null
                                      : () => _sendFriendRequest(userId),
                                  tooltip: 'Send a request',
                                  icon: const Icon(
                                    Icons.person_add_alt_outlined,
                                    size: 20,
                                  ),
                                )
                              : TextButton(
                                  onPressed: userId.isEmpty
                                      ? null
                                      : () => _sendFriendRequest(userId),
                                  child: const Text('Request'),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
