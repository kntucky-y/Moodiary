part of 'journal_screen.dart';

/// Entries beside the open page.
class _JournalLaptop extends StatelessWidget {
  const _JournalLaptop({required this.page});

  final _JournalScreenState page;

  @override
  Widget build(BuildContext context) {
    final archived = page._showArchived;
    final entries = archived ? page._archivedEntries : page._activeEntries;
    final open = Drafts.journal;
    return LaptopSplit(
      title: archived ? 'Archive' : 'Journal',
      actions: [
        IconButton(
          onPressed: page._toggleArchived,
          tooltip: archived ? 'Show active entries' : 'Show archived entries',
          icon: Icon(
            archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            size: 20,
          ),
        ),
        if (!archived)
          LaptopButton(
            label: 'New entry',
            icon: Icons.add_rounded,
            primary: true,
            onPressed: page._openEditor,
          ),
      ],
      list: page._loading && entries.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : entries.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                archived
                    ? 'Your archive is empty.'
                    : 'No entries yet. Start with a few words about today.',
                style: laptopMuted(context),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: entries.length,
              itemBuilder: (context, index) => Reveal(
                id: 'journal-${entries[index].id}',
                child: _EntryRow(
                  page: page,
                  entry: entries[index],
                  selected: entries[index].id == open?.entryId,
                ),
              ),
            ),
      hint: 'Choose an entry, or start a new one',
      detailKey: open,
      detail: open == null ? null : _LinedPage(page: page, open: open),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.page,
    required this.entry,
    required this.selected,
  });

  final _JournalScreenState page;
  final _JournalEntry entry;
  final bool selected;

  String _when(BuildContext context) {
    final date = DateUtils.dateOnly(entry.createdAt);
    final days = DateUtils.dateOnly(DateTime.now()).difference(date).inDays;
    if (days == 0) return 'Today';
    if (days < 7) return page._formatWeekday(date).substring(0, 3);
    final words = MaterialLocalizations.of(context);
    return days < 300
        ? words.formatShortMonthDay(date)
        : words.formatShortDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final archived = page._showArchived;
    final working = page._workingIds.contains(entry.id);
    return LaptopListItem(
      selected: selected,
      onTap: archived ? null : () => page._openEditor(existing: entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Drawing(asset: _kTagAssets[entry.tag] ?? 'assets/okay.png', size: 32),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: laptopStrong(context),
                      ),
                    ),
                    Text(
                      _when(context),
                      style: laptopMuted(context).copyWith(fontSize: 12),
                    ),
                  ],
                ),
                Text(
                  entry.content.replaceAll('\n', ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: laptopMuted(context),
                ),
                if (archived)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        LaptopButton(
                          label: 'Recover',
                          icon: Icons.unarchive_outlined,
                          busy: working,
                          onPressed: () => page._recoverEntry(entry),
                        ),
                        IconButton(
                          onPressed: working
                              ? null
                              : () => page._hardDeleteEntry(entry),
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline, size: 20),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (!archived)
            IconButton(
              onPressed: working ? null : () => page._archiveEntry(entry),
              tooltip: 'Archive ${entry.title}',
              icon: Icon(
                Icons.archive_outlined,
                size: 20,
                color: context.mdMutedText,
              ),
            ),
        ],
      ),
    );
  }
}

/// The open page, ready to write on.
class _LinedPage extends StatelessWidget {
  const _LinedPage({required this.page, required this.open});

  final _JournalScreenState page;
  final JournalPage open;

  static InputDecoration _plain(BuildContext context, String hint) =>
      InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: context.mdMutedText),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      );

  @override
  Widget build(BuildContext context) {
    const size = 16.0;
    const spacing = 2.5;
    final line = MediaQuery.textScalerOf(context).scale(size) * spacing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: open.title,
            autofocus: open.entryId == null,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            style: TextStyle(
              fontSize: 24,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: context.mdPrimaryText,
            ),
            decoration: _plain(context, 'Title'),
          ),
          Text(
            MaterialLocalizations.of(context).formatFullDate(open.date),
            style: laptopMuted(context),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, space) => SingleChildScrollView(
                child: CustomPaint(
                  painter: _PaperLines(gap: line, color: context.mdLine),
                  child: TextField(
                    controller: open.content,
                    minLines: math.max(1, space.maxHeight ~/ line),
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(
                      fontSize: size,
                      height: spacing,
                      color: context.mdPrimaryText,
                    ),
                    // Keeps every row as tall as the lines, emoji included.
                    strutStyle: const StrutStyle(
                      fontSize: size,
                      height: spacing,
                      forceStrutHeight: true,
                    ),
                    decoration: _plain(context, 'Write about your day'),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  for (final tag in _kTags)
                    _FaceChoice(
                      tag: tag,
                      selected: tag == open.tag,
                      onTap: () => page._chooseTag(tag),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  ListenableBuilder(
                    listenable: Listenable.merge([open.title, open.content]),
                    builder: (context, _) => Text(
                      open.unsaved ? 'Not saved yet' : '',
                      style: laptopMuted(context),
                    ),
                  ),
                  LaptopButton(
                    label: 'Save entry',
                    icon: Icons.check_rounded,
                    primary: true,
                    busy: page._saving,
                    onPressed: page._saveOpenPage,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FaceChoice extends StatelessWidget {
  const _FaceChoice({
    required this.tag,
    required this.selected,
    required this.onTap,
  });

  final String tag;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(context.mdRadiusSm);
    return Tooltip(
      message: tag[0].toUpperCase() + tag.substring(1),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: corners,
          focusColor: Colors.transparent,
          child: FocusRing(
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? context.mdSoftSurface : null,
                borderRadius: corners,
                border: Border.all(
                  color: selected ? context.mdMutedText : Colors.transparent,
                ),
              ),
              padding: const EdgeInsets.all(4),
              child: Drawing(asset: _kTagAssets[tag]!, size: 36),
            ),
          ),
        ),
      ),
    );
  }
}

class _PaperLines extends CustomPainter {
  const _PaperLines({required this.gap, required this.color});

  final double gap;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = color;
    for (var y = gap; y <= size.height + 0.5; y += gap) {
      canvas.drawRect(Rect.fromLTWH(0, y - 1, size.width, 1), pen);
    }
  }

  @override
  bool shouldRepaint(_PaperLines old) => gap != old.gap || color != old.color;
}
