part of 'notifications_screen.dart';

class _NotificationsLaptop extends StatelessWidget {
  const _NotificationsLaptop({required this.page});

  final _NotificationsScreenState page;

  static String _day(Map<String, dynamic> item) {
    final time = DateTime.tryParse('${item['createdAt']}');
    if (time == null) return 'Earlier';
    return switch (DateUtils.dateOnly(
      DateTime.now(),
    ).difference(DateUtils.dateOnly(time.toLocal())).inDays) {
      <= 0 => 'Today',
      1 => 'Yesterday',
      _ => 'Earlier',
    };
  }

  @override
  Widget build(BuildContext context) {
    final items = page._items;
    final unreadOnly = page._showUnreadOnly;
    final days = <String, List<Map<String, dynamic>>>{};
    for (final item in items) {
      days.putIfAbsent(_day(item), () => []).add(item);
    }
    return NotificationListener<ScrollNotification>(
      onNotification: page._loadMoreNearEnd,
      child: LaptopPage(
        title: 'Notifications',
        subtitle: '${page._unreadCount} unread',
        actions: [
          IconButton(
            onPressed: () => page._setUnreadOnly(!unreadOnly),
            isSelected: unreadOnly,
            tooltip: unreadOnly ? 'Show all' : 'Show unread only',
            icon: const Icon(Icons.filter_list_rounded),
            selectedIcon: const Icon(Icons.filter_list_off_rounded),
          ),
          if (LaptopScope.of(context))
            IconButton(
              onPressed: page._loading ? null : () => page._load(reset: true),
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded),
            ),
          IconButton(
            onPressed: page._unreadCount == 0 ? null : page._markAllAsRead,
            tooltip: 'Mark all as read',
            icon: const Icon(Icons.done_all_rounded),
          ),
        ],
        children: [
          if (page._loading)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            GlassContainer(
              padding: const EdgeInsets.all(24),
              child: Text(
                unreadOnly
                    ? 'You have read everything.'
                    : 'No notifications yet.',
                textAlign: TextAlign.center,
                style: laptopMuted(context),
              ),
            ),
          if (!page._loading)
            for (final MapEntry(key: day, value: items) in days.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                child: LaptopHeading(day),
              ),
              GlassContainer(
                margin: const EdgeInsets.only(bottom: 16),
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(context.mdRadiusLg),
                  child: Column(
                    children: [
                      for (final (index, item) in items.indexed) ...[
                        if (index > 0)
                          const Divider(height: 1, indent: 16, endIndent: 16),
                        _NotificationRow(
                          key: ValueKey('notif-${item['id']}'),
                          page: page,
                          item: item,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          if (page._loadingMore)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({super.key, required this.page, required this.item});

  final _NotificationsScreenState page;
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final id = '${item['id'] ?? ''}';
    final read = item['isRead'] as bool? ?? false;
    final time = DateTime.tryParse('${item['createdAt']}');
    final laptop = LaptopScope.of(context);
    final row = Reveal(
      id: 'notification-$id',
      child: InkWell(
        onTap: () => page._openItem(item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            spacing: 16,
            children: [
              Icon(page._icon(item), size: 20, color: context.mdMutedText),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      page._title(item),
                      semanticsLabel: read
                          ? null
                          : '${page._title(item)}, unread',
                      style: read
                          ? laptopMuted(context)
                          : laptopStrong(context),
                    ),
                    Text(
                      page._subtitle(item),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: laptopMuted(context),
                    ),
                  ],
                ),
              ),
              if (time != null)
                Text(
                  shortAgo(context, time),
                  style: laptopMuted(context).copyWith(fontSize: 12),
                ),
              Row(
                children: [
                  if (!read)
                    IconButton(
                      onPressed: id.isEmpty ? null : () => page._markAsRead(id),
                      tooltip: 'Mark as read',
                      icon: const Icon(Icons.check_rounded, size: 20),
                    ),
                  if (laptop)
                    IconButton(
                      onPressed: id.isEmpty ? null : () => page._deleteItem(id),
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline, size: 20),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (laptop || id.isEmpty) return row;
    return Dismissible(
      key: ValueKey(id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: context.mdDanger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Icon(Icons.delete_outline, color: context.mdSurface),
      ),
      onDismissed: (_) => page._deleteItem(id),
      child: row,
    );
  }
}
