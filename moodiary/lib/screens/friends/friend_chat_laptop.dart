part of 'friend_chat_screen.dart';

/// The chat beside the list of buddies.
class _ChatLaptop extends StatelessWidget {
  const _ChatLaptop({required this.chat});

  final _FriendChatScreenState chat;

  Future<void> _openProfile(BuildContext context) async {
    final postId = await showUserProfilePopup(
      context,
      userId: chat.widget.friendUserId,
    );
    if (postId != null) await chat._openForumPost(postId);
  }

  @override
  Widget build(BuildContext context) {
    final friend = chat.widget;
    final avatar = chat._cachedAvatarImage(friend.friendAvatarUrl);
    final mood = friend.friendMoodAsset;
    final items = chat._buildChatItems();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 16, 24, 16),
          child: Row(
            spacing: 12,
            children: [
              BuddyAvatar(name: friend.friendName, image: avatar),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        friend.friendName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: laptopStrong(context).copyWith(fontSize: 16),
                      ),
                    ),
                    if (friend.friendMoodLabel != null)
                      Text(
                        'Feeling ${friend.friendMoodLabel!.toLowerCase()}',
                        style: laptopMuted(context),
                      ),
                  ],
                ),
              ),
              if (mood != null) Drawing(asset: mood, size: 40),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Chat menu',
                icon: const Icon(Icons.more_vert),
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  if (friend.friendUserId.isNotEmpty)
                    PopupMenuItem(
                      value: () => _openProfile(context),
                      child: const IconLabel(
                        Icons.person_outline,
                        'View profile',
                      ),
                    ),
                  PopupMenuItem(
                    value: () => chat._onMenuAction(_ChatMenuAction.search),
                    child: const IconLabel(Icons.search, 'Search messages'),
                  ),
                  PopupMenuItem(
                    value: () => chat._onMenuAction(_ChatMenuAction.clearChat),
                    child: const IconLabel(
                      Icons.delete_sweep_outlined,
                      'Clear chat',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Divider(height: 1, color: context.mdLine),
        Expanded(
          child: chat._loading
              ? const Center(child: CircularProgressIndicator())
              : chat._messages.isEmpty && !chat._friendTyping
              ? Center(
                  child: Text(
                    'Say hi to ${friend.friendName}',
                    style: laptopMuted(context),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, panel) => Align(
                    alignment: Alignment.bottomCenter,
                    child: NotificationListener(
                      onNotification: chat._followNewest,
                      child: ListView.builder(
                        controller: chat._scrollController,
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(32, 24, 32, 12),
                        itemCount: items.length + (chat._friendTyping ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == items.length) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                '${friend.friendName} is writing',
                                style: laptopMuted(context),
                              ),
                            );
                          }
                          final item = items[index];
                          if (item.isDate) {
                            return Padding(
                              padding: const EdgeInsets.only(
                                top: 12,
                                bottom: 24,
                              ),
                              child: Text(
                                chat._formatDateHeader(item.date!),
                                textAlign: TextAlign.center,
                                style: laptopMuted(
                                  context,
                                ).copyWith(fontSize: 12),
                              ),
                            );
                          }
                          return _LaptopBubble(
                            key: ValueKey(item.message!.id),
                            chat: chat,
                            message: item.message!,
                            maxWidth: math.min(panel.maxWidth * 0.68, 560),
                          );
                        },
                      ),
                    ),
                  ),
                ),
        ),
        LaptopComposer(
          controller: chat._input,
          hint: 'Send some support',
          button: 'Send',
          maxLength: _kMaxMessageLength,
          busy: chat._sending,
          onChanged: chat._handleInputChanged,
          onSend: chat._sendMessage,
        ),
      ],
    );
  }
}

/// A message. Its menu shows under the pointer or with the keyboard focus.
class _LaptopBubble extends StatefulWidget {
  const _LaptopBubble({
    super.key,
    required this.chat,
    required this.message,
    required this.maxWidth,
  });

  final _FriendChatScreenState chat;
  final _FriendMessage message;
  final double maxWidth;

  @override
  State<_LaptopBubble> createState() => _LaptopBubbleState();
}

class _LaptopBubbleState extends State<_LaptopBubble> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final mine = message.isMine;
    final color = mine ? context.mdOnAccentSoft : context.mdPrimaryText;
    final bubble = Flexible(
      child: Container(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: mine ? context.mdAccentSoft : context.mdSoftSurface,
          borderRadius: BorderRadius.circular(context.mdRadiusMd),
          border: message.id == widget.chat._highlightedMessageId
              ? Border.all(width: 2, color: context.mdPrimaryText)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              message.isUnsent ? 'Message unsent' : message.text,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: color,
                fontStyle: message.isUnsent ? FontStyle.italic : null,
              ),
            ),
            Text(
              message.pending
                  ? 'Sending'
                  : widget.chat._formatTime(message.createdAt),
              style: TextStyle(fontSize: 12, height: 1.5, color: color),
            ),
          ],
        ),
      ),
    );
    final menu = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: Opacity(
        opacity: _hovered || _focused ? 1 : 0,
        child: PopupMenuButton<VoidCallback>(
          tooltip: 'Message menu',
          enabled: !message.pending,
          icon: const Icon(Icons.more_horiz),
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: () => widget.chat._deleteMessage(message),
              child: const IconLabel(Icons.delete_outline, 'Delete for me'),
            ),
            if (mine && !message.isUnsent)
              PopupMenuItem(
                value: () => widget.chat._unsendMessage(message),
                child: const IconLabel(Icons.undo_rounded, 'Unsend'),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Row(
          mainAxisAlignment: mine
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          spacing: 4,
          children: mine ? [menu, bubble] : [bubble, menu],
        ),
      ),
    );
  }
}
