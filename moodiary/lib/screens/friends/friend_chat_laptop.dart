part of 'friend_chat_screen.dart';

/// A chat: beside the list of buddies on laptops, a page of its own on phones.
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
    final laptop = friend.onClose != null;
    final menu = PopupMenuButton<VoidCallback>(
      tooltip: 'Chat menu',
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (friend.friendUserId.isNotEmpty)
          PopupMenuItem(
            value: () => _openProfile(context),
            child: const IconLabel(Icons.person_outline, 'View profile'),
          ),
        PopupMenuItem(
          value: () => chat._onMenuAction(_ChatMenuAction.search),
          child: const IconLabel(Icons.search, 'Search messages'),
        ),
        PopupMenuItem(
          value: () => chat._onMenuAction(_ChatMenuAction.clearChat),
          child: const IconLabel(Icons.delete_sweep_outlined, 'Clear chat'),
        ),
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (laptop) ...[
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
                menu,
              ],
            ),
          ),
          Divider(height: 1, color: context.mdLine),
        ],
        Expanded(
          child: chat._loading
              ? LoadingShapes(
                  rows: 3,
                  padding: EdgeInsets.fromLTRB(
                    laptop ? 32 : 16,
                    MediaQuery.paddingOf(context).top + 24,
                    laptop ? 32 : 16,
                    12,
                  ),
                )
              : chat._messages.isEmpty && !chat._friendTyping
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: chat._failed
                        ? LoadFailed(
                            what: 'this chat',
                            onRetry: chat._retryHistory,
                          )
                        : PageNote(
                            asset: 'assets/tongue.png',
                            text: 'Say hi to ${friend.friendName}',
                          ),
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
                        padding: laptop
                            ? const EdgeInsets.fromLTRB(32, 24, 32, 12)
                            : EdgeInsets.fromLTRB(
                                16,
                                MediaQuery.paddingOf(context).top + 8,
                                16,
                                12,
                              ),
                        itemCount: items.length + (chat._friendTyping ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == items.length) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: TypingDots(
                                  label: '${friend.friendName} is writing',
                                ),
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
                          return SlideIn(
                            key: ValueKey(
                              chat._rowOf[item.message!.id] ?? item.message!.id,
                            ),
                            active: chat._arriving.remove(item.message!.id),
                            mine: item.message!.isMine,
                            child: _LaptopBubble(
                              chat: chat,
                              message: item.message!,
                              maxWidth: math.min(
                                panel.maxWidth * (laptop ? 0.68 : 0.8),
                                560,
                              ),
                            ),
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
    if (laptop) return content;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PhoneHeader(
        title: friend.friendName,
        subtitle: friend.friendMoodLabel == null
            ? null
            : 'Feeling ${friend.friendMoodLabel!.toLowerCase()}',
        leading: BuddyAvatar(name: friend.friendName, image: avatar),
        actions: [
          if (mood != null) Drawing(asset: mood, size: 40),
          menu,
        ],
      ),
      body: Builder(builder: (_) => content),
    );
  }
}

/// A message. Its menu shows under the pointer, with the keyboard focus, or on
/// phones after a long press.
class _LaptopBubble extends StatefulWidget {
  const _LaptopBubble({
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
    final phone = widget.chat.widget.onClose == null;
    final text = message.isUnsent ? 'Message unsent' : message.text;
    final style = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: color,
      fontStyle: message.isUnsent ? FontStyle.italic : null,
    );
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
            if (phone)
              Text(text, style: style)
            else
              SelectableText(text, style: style),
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
    if (phone) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          mainAxisAlignment: mine
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: message.pending
                  ? null
                  : () => widget.chat._showMessageActions(message),
              child: bubble.child,
            ),
          ],
        ),
      );
    }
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
