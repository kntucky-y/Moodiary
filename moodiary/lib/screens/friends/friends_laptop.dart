part of 'friends_screen.dart';

/// Requests and buddies beside the open chat.
class _BuddiesLaptop extends StatelessWidget {
  const _BuddiesLaptop({required this.page});

  final _FriendsScreenState page;

  @override
  Widget build(BuildContext context) {
    final buddy = page._openBuddy;
    return LaptopSplit(
      title: 'Buddies',
      actions: [
        LaptopButton(
          label: 'Find friends',
          icon: Icons.person_add_alt_outlined,
          primary: true,
          onPressed: page._openAddFriendSheet,
        ),
      ],
      list: page._loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                if (page._incoming.isNotEmpty)
                  _ListHeading(
                    page._incoming.length == 1
                        ? '1 request'
                        : '${page._incoming.length} requests',
                  ),
                for (final request in page._incoming)
                  _RequestRow(
                    name: request.name,
                    actions: [
                      LaptopButton(
                        label: 'Accept',
                        icon: Icons.check_rounded,
                        primary: true,
                        onPressed: () => page._acceptRequest(request.id),
                      ),
                      IconButton(
                        onPressed: () => page._rejectRequest(request.id),
                        tooltip: 'Decline',
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                if (page._outgoing.isNotEmpty)
                  const _ListHeading('Waiting for an answer'),
                for (final request in page._outgoing)
                  _RequestRow(
                    name: request.name,
                    actions: [
                      IconButton(
                        onPressed: () => page._rejectRequest(request.id),
                        tooltip: 'Cancel request',
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                if (page._incoming.isNotEmpty || page._outgoing.isNotEmpty)
                  const SizedBox(height: 16),
                if (page._friends.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No buddies yet. Find friends to start a chat.',
                      style: laptopMuted(context),
                    ),
                  ),
                for (final friend in page._friends)
                  Reveal(
                    id: 'friend-${friend.id}',
                    child: _BuddyRow(
                      page: page,
                      friend: friend,
                      selected: !page._findingFriends && friend == buddy,
                    ),
                  ),
              ],
            ),
      hint: 'Choose a buddy to start chatting',
      detailKey: page._findingFriends ? 'find' : buddy?.id,
      detail: page._findingFriends
          ? UserDiscoveryScreen(
              onClose: page._open,
              onRequested: page._loadFriends,
            )
          : buddy == null
          ? null
          : page._chatWith(buddy, onClose: page._open),
    );
  }
}

class _ListHeading extends StatelessWidget {
  const _ListHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Semantics(
      header: true,
      child: Text(text, style: laptopMuted(context)),
    ),
  );
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.name, required this.actions});

  final String name;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: laptopStrong(context),
          ),
        ),
        ...actions,
      ],
    ),
  );
}

class _BuddyRow extends StatelessWidget {
  const _BuddyRow({
    required this.page,
    required this.friend,
    required this.selected,
  });

  final _FriendsScreenState page;
  final _FriendSummary friend;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final sentAt = friend.lastMessageAt;
    final mood = friend.currentMoodAsset;
    final note = friend.relationshipRole == 'partner'
        ? 'Partner'
        : friend.partnerStatus == 'pendingIncoming'
        ? 'Partner request'
        : null;
    return LaptopListItem(
      selected: selected,
      onTap: () => page._openChat(friend),
      child: Row(
        spacing: 12,
        children: [
          BuddyAvatar(
            name: friend.name,
            image: avatarImageProvider(friend.avatarUrl),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        friend.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: laptopStrong(context),
                      ),
                    ),
                    if (sentAt != null)
                      Text(
                        shortAgo(context, sentAt),
                        style: laptopMuted(context).copyWith(fontSize: 12),
                      ),
                  ],
                ),
                Text(
                  friend.lastMessage ?? 'No messages yet',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: laptopMuted(context),
                ),
                if (note != null)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.mdAccentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      note,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.mdOnAccentSoft,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // A narrow list keeps its room for names. The open chat has the face.
          if (mood != null && LaptopScope.roomyOf(context))
            Semantics(
              label: 'Feeling ${friend.currentMoodLabel?.toLowerCase()}',
              child: Drawing(asset: mood, size: 28),
            ),
          PopupMenuButton<String>(
            tooltip: 'More for ${friend.name}',
            icon: const Icon(Icons.more_horiz),
            onSelected: (action) => page._doFriendAction(friend, action),
            itemBuilder: (_) => [
              for (final (value, icon, label) in [
                ('profile', Icons.person_outline, 'View profile'),
                if (friend.relationshipRole == 'partner')
                  (
                    'partner_remove',
                    Icons.heart_broken_outlined,
                    'Remove partner role',
                  )
                else if (friend.partnerStatus == 'pendingIncoming') ...[
                  (
                    'partner_accept',
                    Icons.check_rounded,
                    'Accept partner request',
                  ),
                  (
                    'partner_decline',
                    Icons.close_rounded,
                    'Decline partner request',
                  ),
                ] else if (friend.partnerStatus == 'pendingOutgoing')
                  ('partner_pending', Icons.schedule, 'Partner request pending')
                else
                  (
                    'partner_request',
                    Icons.favorite_border_rounded,
                    'Request partner role',
                  ),
                ('unfriend', Icons.person_remove_outlined, 'Unfriend'),
              ])
                PopupMenuItem(value: value, child: IconLabel(icon, label)),
            ],
          ),
        ],
      ),
    );
  }
}
