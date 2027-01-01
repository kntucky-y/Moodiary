part of 'forums_screen.dart';

String _count(int count, String thing) =>
    '$count $thing${count == 1 ? '' : 's'}';

/// Posts beside the open post and its comments.
class _ForumsLaptop extends StatelessWidget {
  const _ForumsLaptop({required this.page});

  final _ForumsScreenState page;

  @override
  Widget build(BuildContext context) {
    final posts = page._visiblePosts;
    final archived = page._showArchived;
    final open = page._posts
        .where((post) => post.id == page._activePostId)
        .firstOrNull;
    return LaptopSplit(
      title: archived ? 'Archive' : 'Forums',
      actions: [
        IconButton(
          onPressed: () => page._fetchPosts(silent: false),
          tooltip: 'Refresh posts',
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
        IconButton(
          onPressed: page._toggleArchived,
          tooltip: archived ? 'Show active posts' : 'Show archived posts',
          icon: Icon(
            archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            size: 20,
          ),
        ),
        if (!archived)
          LaptopButton(
            label: 'New post',
            icon: Icons.add_rounded,
            primary: true,
            onPressed: page._showComposerDialog,
          ),
      ],
      list: page._loading
          ? const LoadingShapes(padding: EdgeInsets.fromLTRB(16, 0, 16, 24))
          : posts.isEmpty
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [_ForumsNote(page: page)],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Folding(
                  children: [
                    for (final post in posts)
                      Reveal(
                        key: ValueKey(post.id),
                        id: 'post-${post.id}',
                        child: LaptopListItem(
                          selected: post.id == open?.id,
                          onTap: () => page._openPostDetail(post.id),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                post.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: laptopStrong(context),
                              ),
                              Text(
                                post.content.replaceAll('\n', ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: laptopMuted(context),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                spacing: 16,
                                children: [
                                  IconCount(
                                    icon: post.likedByMe
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    count: post.likes,
                                    label: _count(post.likes, 'like'),
                                  ),
                                  IconCount(
                                    icon: Icons.chat_bubble_outline,
                                    count: post.commentCount,
                                    label: _count(post.commentCount, 'comment'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
      hint: 'Choose a post to read it',
      detailKey: open?.id,
      detail: open == null ? null : _PostLaptop(page: page, post: open),
    );
  }
}

/// Shown in place of the posts when there are none.
class _ForumsNote extends StatelessWidget {
  const _ForumsNote({required this.page});

  final _ForumsScreenState page;

  @override
  Widget build(BuildContext context) {
    final archived = page._showArchived;
    if (page._failed) {
      return LoadFailed(
        what: archived ? 'your archive' : 'the forums',
        onRetry: () => page._fetchPosts(silent: false),
      );
    }
    return archived
        ? const PageNote(
            asset: 'assets/neutral.png',
            text: 'Your archive is empty.',
          )
        : PageNote(
            asset: 'assets/wink.png',
            text: 'No posts yet. Share the first one.',
            action: 'New post',
            onAction: page._showComposerDialog,
          );
  }
}

class _PostLaptop extends StatefulWidget {
  const _PostLaptop({required this.page, required this.post});

  final _ForumsScreenState page;
  final _ForumPost post;

  @override
  State<_PostLaptop> createState() => _PostLaptopState();
}

class _PostLaptopState extends State<_PostLaptop> {
  late final _comment = DraftController('post-${widget.post.id}');
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_comment.text.trim().isEmpty) return;
    setState(() => _sending = true);
    final added = await widget.page._addComment(widget.post, _comment.text);
    if (!mounted) {
      if (added) Drafts.texts.remove(_comment.draftKey);
      return;
    }
    if (added) _comment.clear();
    setState(() => _sending = false);
  }

  Future<void> _openAuthor() async {
    final postId = await showUserProfilePopup(
      context,
      userId: widget.post.authorId!,
    );
    if (postId != null && mounted) LaptopNav.instance.openPost(postId);
  }

  String _when(DateTime time) {
    final words = MaterialLocalizations.of(context);
    return switch (DateUtils.dateOnly(
      DateTime.now(),
    ).difference(DateUtils.dateOnly(time)).inDays) {
      0 => 'today',
      1 => 'yesterday',
      _ => words.formatMediumDate(time),
    };
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final post = widget.post;
    final created = post.createdAt;
    final working = page._workingPostIds.contains(post.id);
    final laptop = LaptopScope.of(context);
    final known = !post.isAnonymous && (post.authorId ?? '').isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: laptop
                ? const EdgeInsets.fromLTRB(32, 32, 32, 24)
                : EdgeInsets.fromLTRB(
                    20,
                    MediaQuery.paddingOf(context).top + 8,
                    20,
                    24,
                  ),
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: SelectableText(
                          post.title,
                          style: TextStyle(
                            fontSize: 24,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: context.mdPrimaryText,
                          ),
                        ),
                      ),
                      SizedBox(height: known ? 0 : 8),
                      Row(
                        children: [
                          if (known)
                            InkWell(
                              onTap: _openAuthor,
                              borderRadius: BorderRadius.circular(4),
                              child: FocusRing(
                                radius: 4,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    post.author,
                                    style: laptopMuted(context).copyWith(
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            Text(post.author, style: laptopMuted(context)),
                          if (created != null)
                            Text(
                              ', ${_when(created)}',
                              style: laptopMuted(context),
                            ),
                        ],
                      ),
                      SizedBox(height: known ? 4 : 16),
                      SelectableText(
                        post.content,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.75,
                          color: context.mdPrimaryText,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          LaptopButton(
                            label: post.likedByMe ? 'Unlike' : 'Like',
                            icon: post.likedByMe
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            count: post.likes,
                            primary: post.likedByMe,
                            onPressed: () => page._toggleLike(post.id),
                          ),
                          if (post.isMine && page._showArchived) ...[
                            LaptopButton(
                              label: 'Restore',
                              icon: Icons.unarchive_outlined,
                              busy: working,
                              onPressed: () => page._recoverPost(post.id),
                            ),
                            IconButton(
                              onPressed: working
                                  ? null
                                  : () => page._deletePostPermanently(post.id),
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline, size: 20),
                            ),
                          ] else if (post.isMine)
                            IconButton(
                              onPressed: () => page._archivePost(post.id),
                              tooltip: 'Archive',
                              icon: const Icon(
                                Icons.archive_outlined,
                                size: 20,
                              ),
                            ),
                          if (!page._showArchived)
                            IconButton(
                              onPressed: () => page._showReportDialog(post.id),
                              tooltip: 'Report',
                              icon: const Icon(Icons.flag_outlined, size: 20),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Divider(height: 1, color: context.mdLine),
                      const SizedBox(height: 24),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconCount(
                          icon: Icons.chat_bubble_outline,
                          count: post.commentCount,
                          label: _count(post.commentCount, 'comment'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (post.comments.isEmpty &&
                          page._loadingDetailPostIds.contains(post.id))
                        const LoadingShapes(rows: 2),
                      for (final comment in post.comments)
                        _CommentRow(comment: comment),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!page._showArchived)
          LaptopComposer(
            controller: _comment,
            hint: 'Add a kind comment',
            button: 'Comment',
            busy: _sending,
            onSend: _send,
          ),
      ],
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow({required this.comment});

  final _ForumComment comment;

  @override
  Widget build(BuildContext context) {
    final avatar = avatarImageProvider(comment.authorAvatarUrl);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (avatar == null)
            Drawing(asset: comment.moodAsset, size: 32)
          else
            CircleAvatar(radius: 16, backgroundImage: avatar),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  comment.isAnonymous ? 'Anonymous' : comment.authorName,
                  style: laptopStrong(context),
                ),
                SelectableText(
                  comment.text,
                  style: laptopMuted(
                    context,
                  ).copyWith(color: context.mdPrimaryText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Phones: a feed of posts, and one post at a time.
class _ForumsPhone extends StatelessWidget {
  const _ForumsPhone({required this.page});

  final _ForumsScreenState page;

  @override
  Widget build(BuildContext context) {
    final posts = page._visiblePosts;
    final archived = page._showArchived;
    final open = page._posts
        .where((post) => post.id == page._activePostId)
        .firstOrNull;
    if (open != null) {
      return Scaffold(
        key: ValueKey(open.id),
        extendBodyBehindAppBar: true,
        appBar: PhoneHeader(
          title: 'Post',
          back: true,
          onBack: page._closePostDetail,
        ),
        body: _PostLaptop(page: page, post: open),
      );
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PhoneHeader(
        title: archived
            ? 'Archived posts'
            : page.widget.inShell
            ? 'Community'
            : 'Forums',
        back: archived,
        onBack: archived ? page._toggleArchived : null,
        actions: [
          if (!archived) ...[
            IconButton(
              onPressed: page._toggleArchived,
              tooltip: 'Show archived posts',
              icon: const Icon(Icons.archive_outlined),
            ),
            IconButton(
              onPressed: page._showComposerDialog,
              tooltip: 'New post',
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ],
        bottom: page.widget.inShell && !archived
            ? const CommunitySwitch(selected: MoodiaryTab.forums)
            : null,
      ),
      body: Builder(
        builder: (context) => page._loading
            ? LoadingShapes(padding: phonePagePadding(context))
            : RefreshIndicator(
                edgeOffset: MediaQuery.paddingOf(context).top,
                onRefresh: page._fetchPosts,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: phonePagePadding(context),
                  children: [
                    if (page._showMineOnly && !archived)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: page._showEveryone,
                          icon: const Icon(Icons.filter_alt_off, size: 20),
                          label: const Text('Showing only my posts'),
                        ),
                      ),
                    if (posts.isEmpty) _ForumsNote(page: page),
                    Folding(
                      children: [
                        for (final post in posts)
                          Reveal(
                            key: ValueKey(post.id),
                            id: 'post-${post.id}',
                            child: _PostCard(page: page, post: post),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// A post in the feed, tinted with its own color.
class _PostCard extends StatelessWidget {
  const _PostCard({required this.page, required this.post});

  final _ForumsScreenState page;
  final _ForumPost post;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(context.mdRadiusLg);
    return GlassContainer(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.zero,
      tint: Color.alphaBlend(
        post.cardColor.withValues(alpha: context.isDarkMode ? 0.12 : 0.28),
        context.mdGlass,
      ),
      child: InkWell(
        onTap: () => page._openPostDetail(post.id),
        borderRadius: corners,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  if (post.isAnonymous)
                    Drawing(asset: post.doodleAsset, size: 44, ink: true)
                  else
                    BuddyAvatar(
                      name: post.author,
                      image: avatarImageProvider(post.authorAvatarUrl),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: laptopStrong(context).copyWith(fontSize: 16),
                        ),
                        Text(
                          post.content,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: laptopMuted(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 44),
                  TextButton.icon(
                    onPressed: () => page._toggleLike(post.id),
                    icon: Pop(
                      on: post.likedByMe,
                      child: Icon(
                        post.likedByMe
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 20,
                      ),
                    ),
                    label: Semantics(
                      label:
                          '${post.likedByMe ? 'Unlike' : 'Like'}, '
                          '${_count(post.likes, 'like')}',
                      excludeSemantics: true,
                      child: RollingCount(post.likes),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconCount(
                    icon: Icons.chat_bubble_outline,
                    count: post.commentCount,
                    label: _count(post.commentCount, 'comment'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
