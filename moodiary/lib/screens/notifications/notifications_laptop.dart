part of 'notifications_screen.dart';

class _NotificationsLaptop extends StatelessWidget {
  const _NotificationsLaptop({required this.page});

  final _NotificationsScreenState page;

  @override
  Widget build(BuildContext context) {
    final items = page._items;
    final unreadOnly = page._showUnreadOnly;
    final padding = LaptopPage.padding(context);
    return Scaffold(
      backgroundColor: context.mdScaffold,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: padding,
            child: LaptopPageHeader(
              title: 'Notifications',
              subtitle: '${page._unreadCount} unread',
              actions: [
                IconButton(
                  onPressed: () => page._setUnreadOnly(!unreadOnly),
                  isSelected: unreadOnly,
                  tooltip: unreadOnly ? 'Show all' : 'Show unread only',
                  icon: const Icon(Icons.filter_list_rounded, size: 20),
                  selectedIcon: const Icon(
                    Icons.filter_list_off_rounded,
                    size: 20,
                  ),
                ),
                IconButton(
                  onPressed: page._loading
                      ? null
                      : () => page._load(reset: true),
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
                IconButton(
                  onPressed: items.isEmpty ? null : page._markAllAsRead,
                  tooltip: 'Mark all as read',
                  icon: const Icon(Icons.done_all_rounded, size: 20),
                ),
              ],
            ),
          ),
          Expanded(
            child: page._loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                ? Padding(
                    padding: padding,
                    child: Text(
                      unreadOnly
                          ? 'You have read everything.'
                          : 'No notifications yet.',
                      style: laptopMuted(context),
                    ),
                  )
                : NotificationListener<ScrollNotification>(
                    onNotification: page._loadMoreNearEnd,
                    child: ListView.separated(
                      padding: padding.copyWith(bottom: 48),
                      itemCount: items.length + (page._loadingMore ? 1 : 0),
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: context.mdLine),
                      itemBuilder: (context, index) => index == items.length
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : _NotificationRow(page: page, item: items[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.page, required this.item});

  final _NotificationsScreenState page;
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final id = '${item['id'] ?? ''}';
    final read = item['isRead'] as bool? ?? false;
    final time = DateTime.tryParse('${item['createdAt']}');
    return Reveal(
      id: 'notification-$id',
      child: InkWell(
        onTap: () => page._openItem(item),
        borderRadius: BorderRadius.circular(context.mdRadiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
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
  }
}
