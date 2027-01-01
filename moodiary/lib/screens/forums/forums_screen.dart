import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/drafts.dart';
import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/avatar_utils.dart';
import '../../widgets/glass.dart';
import '../../widgets/motion.dart';
import '../../widgets/phone_header.dart';
import '../../widgets/user_profile_popup.dart';
import '../app_shell.dart';

part 'forums_laptop.dart';

const _kBaseUrl = kBackendBaseUrl;
const _kForumsCacheKey = 'forums_cache_v1';

const _kCardPalette = <Color>[
  Color(0xFFE8DDF6),
  Color(0xFFF5DEE9),
  Color(0xFFD9F0DF),
  Color(0xFFF8F2C9),
  Color(0xFFDDEBFF),
];

const _commentMoodAssets = <String>[
  'assets/terrible.png',
  'assets/bad.png',
  'assets/okay.png',
  'assets/good.png',
  'assets/excellent.png',
];

class ForumsScreen extends StatefulWidget implements LaptopWidePage {
  final String userName;
  final int companionId;
  final String companionName;
  final String? initialPostId;

  /// False when it opens above the sections, to show one post.
  final bool inShell;

  const ForumsScreen({
    super.key,
    required this.userName,
    required this.companionId,
    required this.companionName,
    this.initialPostId,
    this.inShell = false,
  });

  @override
  State<ForumsScreen> createState() => _ForumsScreenState();
}

class _ForumsScreenState extends State<ForumsScreen> {
  bool _loading = true;
  bool _showMineOnly = false;
  bool _showArchived = false;

  String? _token;
  String? _activePostId;
  List<_ForumPost> _posts = [];
  final Set<String> _likeBusyPostIds = <String>{};
  final Set<String> _workingPostIds = <String>{};
  final Set<String> _loadingDetailPostIds = <String>{};
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    if (widget.inShell) {
      LaptopNav.instance.backHandlers[MoodiaryTab.forums] = _backFromPost;
      LaptopNav.instance.postToOpen.addListener(_openRequestedPost);
    }
    _init();
  }

  @override
  void dispose() {
    final nav = LaptopNav.instance;
    nav.postToOpen.removeListener(_openRequestedPost);
    if (nav.backHandlers[MoodiaryTab.forums] == _backFromPost) {
      nav.backHandlers.remove(MoodiaryTab.forums);
    }
    super.dispose();
  }

  bool _backFromPost() {
    if (_activePostId == null) return false;
    _closePostDetail();
    return true;
  }

  /// Opens the post another section asked for, once the posts are here.
  Future<void> _openRequestedPost() async {
    final request = LaptopNav.instance.postToOpen;
    final postId = request.value;
    if (postId == null || _token == null || _loading) return;
    request.value = null;
    bool listed() => _posts.any((post) => post.id == postId);
    if (!listed()) {
      _showArchived = false;
      await _fetchPosts();
      if (!mounted) return;
    }
    if (listed()) {
      _openPostDetail(postId);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That post is no longer available.')),
      );
    }
  }

  Future<void> _init() async {
    final token = await SessionStore.instance.readToken();
    if (!mounted) return;
    setState(() => _token = token);
    if (token == null) {
      setState(() => _loading = false);
    } else {
      await _loadCachedPosts();
      await _fetchPosts();
      if (mounted) await _openRequestedPost();
    }
  }

  Future<void> _loadCachedPosts() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCache = prefs.getString(_kForumsCacheKey);
    if (rawCache == null || rawCache.isEmpty || !mounted) return;
    try {
      final decoded = jsonDecode(rawCache) as Map<String, dynamic>;
      final posts = (decoded['posts'] as List<dynamic>? ?? const [])
          .map((e) => _ForumPost.fromJson(e as Map<String, dynamic>))
          .toList();
      setState(() {
        _posts = posts;
        // Laptops start with nothing open beside the list.
        _activePostId = LaptopScope.of(context)
            ? null
            : decoded['activePostId'] as String?;
        // Always reopen forums in the default public feed to avoid
        // accidentally showing an empty filtered/archive view.
        _showMineOnly = false;
        _showArchived = false;
        _loading = posts.isEmpty;
      });
    } catch (_) {
      // Ignore malformed cache and continue with a network fetch.
    }
  }

  Future<void> _savePostsCache() async {
    final prefs = await SharedPreferences.getInstance();
    final cache = {
      'posts': _posts
          .map(
            (post) => {
              'id': post.id,
              'title': post.title,
              'content': post.content,
              'isAnonymous': post.isAnonymous,
              'authorId': post.authorId,
              'author': post.author,
              'authorAvatarUrl': post.authorAvatarUrl,
              'companionId': post.companionId,
              'likes': post.likes,
              'likedByMe': post.likedByMe,
              'isMine': post.isMine,
              'commentCount': post.commentCount,
              'createdAt': post.createdAt?.toIso8601String(),
              'comments': post.comments
                  .map(
                    (comment) => {
                      'id': comment.id,
                      'moodAsset': comment.moodAsset,
                      'text': comment.text,
                      'isAnonymous': comment.isAnonymous,
                      'authorName': comment.authorName,
                      'authorAvatarUrl': comment.authorAvatarUrl,
                    },
                  )
                  .toList(),
            },
          )
          .toList(),
      'activePostId': _activePostId,
    };
    await prefs.setString(_kForumsCacheKey, jsonEncode(cache));
  }

  Map<String, String> get _authHeaders => {
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  List<_ForumPost> get _visiblePosts =>
      _showMineOnly ? _posts.where((p) => p.isMine).toList() : _posts;

  Future<void> _fetchPosts({bool silent = true}) async {
    if (_token == null) {
      if (_loading) setState(() => _loading = false);
      return;
    }
    if (!silent) {
      setState(() => _loading = true);
    }
    try {
      http.Response resp;
      try {
        resp = await http
            .get(
              Uri.parse('$_kBaseUrl/api/forums?archived=$_showArchived'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 30));
      } on TimeoutException {
        resp = await http
            .get(
              Uri.parse('$_kBaseUrl/api/forums?archived=$_showArchived'),
              headers: _authHeaders,
            )
            .timeout(const Duration(seconds: 45));
      }
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as List<dynamic>;
        final parsed = data
            .map((e) => _ForumPost.fromJson(e as Map<String, dynamic>))
            .toList();
        // The list comes without comments, so the open post keeps its own
        // until its details are here again.
        final open = _posts.where((p) => p.id == _activePostId).firstOrNull;
        final openIndex = parsed.indexWhere((p) => p.id == open?.id);
        if (open != null && openIndex >= 0) parsed[openIndex] = open;
        setState(() {
          _posts = parsed;
          if (widget.initialPostId != null &&
              _posts.any((p) => p.id == widget.initialPostId)) {
            _activePostId = widget.initialPostId;
          }
          if (_activePostId != null &&
              !_posts.any((p) => p.id == _activePostId)) {
            _activePostId = null;
          }
          _loading = false;
        });
        await _savePostsCache();
        final openId = _activePostId;
        if (openId != null && mounted) unawaited(_fetchPostDetail(openId));
      } else {
        setState(() => _loading = false);
        if (!silent || _posts.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to load forums. Please try again.'),
            ),
          );
        }
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() => _loading = false);
      if (!silent || _posts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Forums timed out. Please try again.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (!silent || _posts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to load forums. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _fetchPostDetail(String postId) async {
    if (_token == null || _loadingDetailPostIds.contains(postId)) return;
    setState(() => _loadingDetailPostIds.add(postId));
    try {
      final resp = await http
          .get(
            Uri.parse('$_kBaseUrl/api/forums/$postId'),
            headers: _authHeaders,
          )
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final updated = _ForumPost.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
        final index = _posts.indexWhere((p) => p.id == postId);
        if (index >= 0) {
          setState(() {
            _posts[index] = updated;
          });
          await _savePostsCache();
        }
      }
    } catch (_) {
      // Keep the lightweight post card if detail loading fails.
    } finally {
      if (mounted) {
        setState(() => _loadingDetailPostIds.remove(postId));
      }
    }
  }

  Future<void> _createPost({
    required String title,
    required String content,
    required bool anonymous,
  }) async {
    if (_token == null) return;
    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/forums'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode({
          'title': title,
          'content': content,
          'isAnonymous': anonymous,
          'companionId': widget.companionId,
        }),
      );
      if (!mounted) return;
      if (resp.statusCode == 201) {
        final created = _ForumPost.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
        setState(() {
          if (!_showArchived) {
            _posts.insert(0, created);
          }
        });
        await _savePostsCache();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your post has been published.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to publish post: ${resp.body}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to publish post: $e')));
    }
  }

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String confirmText,
    bool danger = false,
  }) async {
    final result = await showGlassDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              confirmText,
              style: TextStyle(color: danger ? context.mdDanger : null),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _toggleArchived() async {
    setState(() {
      _showArchived = !_showArchived;
      _showMineOnly = false;
      _activePostId = null;
    });
    await _fetchPosts(silent: false);
  }

  Future<void> _archivePost(String postId) async {
    if (_token == null) return;
    final shouldArchive = await _confirmAction(
      title: 'Archive post?',
      message: 'This will move it to Archive and you can recover it later.',
      confirmText: 'Archive',
    );
    if (!shouldArchive) return;

    final removedIndex = _posts.indexWhere((p) => p.id == postId);
    final removedPost = removedIndex >= 0 ? _posts[removedIndex] : null;
    setState(() => _workingPostIds.add(postId));
    try {
      if (removedIndex >= 0) {
        setState(() {
          _posts.removeAt(removedIndex);
          if (_activePostId == postId) _activePostId = null;
        });
        await _savePostsCache();
      }
      final resp = await http.delete(
        Uri.parse('$_kBaseUrl/api/forums/$postId'),
        headers: _authHeaders,
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Post archived.')));
      } else {
        if (removedPost != null && removedIndex >= 0) {
          setState(() {
            _posts.insert(removedIndex, removedPost);
          });
          await _savePostsCache();
          if (!mounted) return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to archive post: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        if (removedPost != null && removedIndex >= 0) {
          setState(() {
            _posts.insert(removedIndex, removedPost);
          });
          await _savePostsCache();
          if (!mounted) return;
        }
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Archive failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _workingPostIds.remove(postId));
      }
    }
  }

  Future<void> _recoverPost(String postId) async {
    if (_token == null) return;
    setState(() => _workingPostIds.add(postId));
    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/forums/$postId/recover'),
        headers: _authHeaders,
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _posts.removeWhere((p) => p.id == postId);
          if (_activePostId == postId) _activePostId = null;
        });
        await _savePostsCache();
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Post restored.')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to restore post: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _workingPostIds.remove(postId));
      }
    }
  }

  Future<void> _deletePostPermanently(String postId) async {
    if (_token == null) return;
    final shouldDelete = await _confirmAction(
      title: 'Delete permanently?',
      message:
          'This permanently deletes the archived post and cannot be undone.',
      confirmText: 'Delete',
      danger: true,
    );
    if (!shouldDelete) return;

    final removedIndex = _posts.indexWhere((p) => p.id == postId);
    final removedPost = removedIndex >= 0 ? _posts[removedIndex] : null;
    setState(() => _workingPostIds.add(postId));
    try {
      if (removedIndex >= 0) {
        setState(() {
          _posts.removeAt(removedIndex);
          if (_activePostId == postId) _activePostId = null;
        });
        await _savePostsCache();
      }
      final resp = await http.delete(
        Uri.parse('$_kBaseUrl/api/forums/$postId/permanent'),
        headers: _authHeaders,
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post permanently deleted.')),
        );
      } else {
        if (removedPost != null && removedIndex >= 0) {
          setState(() {
            _posts.insert(removedIndex, removedPost);
          });
          await _savePostsCache();
          if (!mounted) return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete post: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        if (removedPost != null && removedIndex >= 0) {
          setState(() {
            _posts.insert(removedIndex, removedPost);
          });
          await _savePostsCache();
          if (!mounted) return;
        }
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _workingPostIds.remove(postId));
      }
    }
  }

  Future<void> _toggleLike(String postId) async {
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx < 0 || _token == null) return;
    final post = _posts[idx];
    if (_likeBusyPostIds.contains(post.id)) return;
    final previousLikes = post.likes;
    final previousLikedByMe = post.likedByMe;
    final optimisticLikes = previousLikedByMe
        ? (previousLikes - 1).clamp(0, 1 << 31).toInt()
        : previousLikes + 1;

    setState(() {
      _likeBusyPostIds.add(post.id);
      post.likedByMe = !previousLikedByMe;
      post.likes = optimisticLikes;
    });
    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/forums/${post.id}/like'),
        headers: _authHeaders,
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        setState(() {
          post.likes = (data['likes'] as int?) ?? post.likes;
          post.likedByMe = (data['likedByMe'] as bool?) ?? post.likedByMe;
        });
        await _savePostsCache();
        if (!mounted) return;
      } else {
        setState(() {
          post.likes = previousLikes;
          post.likedByMe = previousLikedByMe;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update like: ${resp.body}')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          post.likes = previousLikes;
          post.likedByMe = previousLikedByMe;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update like: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _likeBusyPostIds.remove(post.id));
      }
    }
  }

  void _openPostDetail(String postId) {
    setState(() {
      _activePostId = postId;
    });
    unawaited(_fetchPostDetail(postId));
  }

  void _showEveryone() => setState(() => _showMineOnly = false);

  void _closePostDetail() {
    setState(() => _activePostId = null);
  }

  Future<void> _showComposerDialog() async {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    bool anonymous = true;

    final draft = await showGlassDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        final primaryText = Theme.of(ctx).colorScheme.onSurface;
        final secondaryText = primaryText.withValues(alpha: 0.7);
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 560),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Create a post',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: primaryText,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          tooltip: 'Close',
                          icon: Icon(
                            Icons.close_rounded,
                            color: context.mdMutedText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: titleController,
                      maxLength: 70,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: primaryText,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'Title',
                        hintStyle: TextStyle(color: secondaryText),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentController,
                      maxLines: 5,
                      maxLength: 300,
                      style: TextStyle(color: primaryText),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: 'What would you like to share?',
                        hintStyle: TextStyle(color: secondaryText),
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          'Post anonymously',
                          style: TextStyle(
                            color: primaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Switch(
                          value: anonymous,
                          onChanged: (v) => setDialogState(() => anonymous = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              final title = titleController.text.trim();
                              final content = contentController.text.trim();
                              if (title.isEmpty || content.isEmpty) return;
                              Navigator.of(ctx).pop({
                                'title': title,
                                'content': content,
                                'anonymous': anonymous,
                              });
                            },
                            child: const Text('Post'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (draft == null) return;
    await _createPost(
      title: draft['title'] as String,
      content: draft['content'] as String,
      anonymous: draft['anonymous'] as bool,
    );
  }

  Future<void> _showReportDialog(String postId) async {
    final postIndex = _posts.indexWhere((p) => p.id == postId);
    if (postIndex < 0 || _token == null) return;
    final reasonCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();

    final payload = await showGlassDialog<Map<String, String>>(
      context: context,
      builder: (ctx) {
        final primaryText = Theme.of(ctx).colorScheme.onSurface;
        final secondaryText = primaryText.withValues(alpha: 0.7);
        return Dialog(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.flag_outlined, color: context.mdDanger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Report post',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: primaryText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      tooltip: 'Close',
                      icon: Icon(Icons.close_rounded, color: secondaryText),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  style: TextStyle(color: primaryText),
                  decoration: InputDecoration(
                    hintText: 'Reason',
                    hintStyle: TextStyle(color: secondaryText),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: detailsCtrl,
                  maxLines: 3,
                  style: TextStyle(color: primaryText),
                  decoration: InputDecoration(
                    hintText: 'Details (optional)',
                    hintStyle: TextStyle(color: secondaryText),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      final reason = reasonCtrl.text.trim();
                      if (reason.isEmpty) return;
                      Navigator.of(ctx).pop({
                        'reason': reason,
                        'details': detailsCtrl.text.trim(),
                      });
                    },
                    child: const Text('Send report'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (payload == null) return;

    try {
      final post = _posts[postIndex];
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/forums/${post.id}/report'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode(payload),
      );
      if (!mounted) return;
      if (resp.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Thanks. "${post.title}" was flagged for review.'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit report: ${resp.body}')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to submit report: $e')));
    }
  }

  /// Answers whether the comment was added.
  Future<bool> _addComment(_ForumPost post, String text) async {
    final trimmed = text.trim();
    if (_token == null || trimmed.isEmpty) return false;

    try {
      final resp = await http.post(
        Uri.parse('$_kBaseUrl/api/forums/${post.id}/comments'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode({
          'text': trimmed,
          'moodAsset':
              _commentMoodAssets[_random.nextInt(_commentMoodAssets.length)],
          'isAnonymous': true,
        }),
      );
      if (!mounted) return resp.statusCode == 201;
      if (resp.statusCode == 201) {
        final updated = _ForumPost.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>,
        );
        setState(() {
          final idx = _posts.indexWhere((p) => p.id == updated.id);
          if (idx >= 0) {
            _posts[idx] = updated;
          }
        });
        await _savePostsCache();
        return true;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add comment: ${resp.body}')),
        );
      }
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to add comment: $e')));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (LaptopScope.of(context)) return _ForumsLaptop(page: this);
    return _ForumsPhone(page: this);
  }
}

class _ForumPost {
  final String id;
  final String title;
  final String content;
  final bool isAnonymous;
  final String? authorId;
  final String author;
  final String? authorAvatarUrl;
  final int companionId;
  final bool isMine;
  final List<_ForumComment> comments;
  final int commentCount;
  final DateTime? createdAt;
  int likes;
  bool likedByMe;

  _ForumPost({
    required this.id,
    required this.title,
    required this.content,
    required this.isAnonymous,
    this.authorId,
    required this.author,
    this.authorAvatarUrl,
    required this.companionId,
    required this.isMine,
    required this.comments,
    required this.commentCount,
    this.createdAt,
    required this.likes,
    required this.likedByMe,
  });

  factory _ForumPost.fromJson(Map<String, dynamic> json) {
    final rawComments = json['comments'] as List<dynamic>? ?? [];
    return _ForumPost(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      isAnonymous: (json['isAnonymous'] as bool?) ?? true,
      authorId: json['authorId'] as String?,
      author: json['authorName'] as String? ?? 'Anonymous',
      authorAvatarUrl: json['authorAvatarUrl'] as String?,
      companionId: (json['companionId'] as int?) ?? 1,
      isMine: (json['isMine'] as bool?) ?? false,
      comments: rawComments
          .map((e) => _ForumComment.fromJson(e as Map<String, dynamic>))
          .toList(),
      commentCount:
          (json['commentCount'] as int?) ??
          (json['comments'] as List<dynamic>? ?? const []).length,
      createdAt: DateTime.tryParse('${json['createdAt']}')?.toLocal(),
      likes: (json['likes'] as int?) ?? 0,
      likedByMe: (json['likedByMe'] as bool?) ?? false,
    );
  }

  Color get cardColor {
    final idx = id.hashCode.abs() % _kCardPalette.length;
    return _kCardPalette[idx];
  }

  String get doodleAsset => 'assets/doodle$companionId.png';
}

class _ForumComment {
  final String id;
  final String moodAsset;
  final String text;
  final bool isAnonymous;
  final String authorName;
  final String? authorAvatarUrl;

  const _ForumComment({
    required this.id,
    required this.moodAsset,
    required this.text,
    required this.isAnonymous,
    required this.authorName,
    this.authorAvatarUrl,
  });

  factory _ForumComment.fromJson(Map<String, dynamic> json) => _ForumComment(
    id: json['id'] as String? ?? '',
    moodAsset: json['moodAsset'] as String? ?? 'assets/okay.png',
    text: json['text'] as String? ?? '',
    isAnonymous: (json['isAnonymous'] as bool?) ?? true,
    authorName: json['authorName'] as String? ?? 'Anonymous',
    authorAvatarUrl: json['authorAvatarUrl'] as String?,
  );
}
