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
          ? const LoadingShapes(padding: EdgeInsets.fromLTRB(16, 0, 16, 24))
          : entries.isEmpty
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [_JournalNote(page: page)],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Folding(
                  children: [
                    for (final entry in entries)
                      Reveal(
                        key: ValueKey(entry.id),
                        id: 'journal-${entry.id}',
                        child: _EntryRow(
                          page: page,
                          entry: entry,
                          selected: entry.id == open?.entryId,
                        ),
                      ),
                  ],
                ),
              ],
            ),
      hint: 'Choose an entry, or start a new one',
      detailKey: open,
      detail: open == null
          ? null
          : _LinedPage(
              open: open,
              saving: page._saving,
              onTag: page._chooseTag,
              onSave: page._saveOpenPage,
            ),
    );
  }
}

/// Shown in place of the entries when there are none.
class _JournalNote extends StatelessWidget {
  const _JournalNote({required this.page});

  final _JournalScreenState page;

  @override
  Widget build(BuildContext context) {
    final archived = page._showArchived;
    if (page._failed) {
      return LoadFailed(
        what: archived ? 'your archive' : 'your entries',
        onRetry: () => page._fetchEntries(archived: archived),
      );
    }
    return archived
        ? const PageNote(
            asset: 'assets/neutral.png',
            text: 'Your archive is empty.',
          )
        : const PageNote(
            asset: 'assets/okay.png',
            text: 'No entries yet. Start with a few words about today.',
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
    final laptop = LaptopScope.of(context);
    return LaptopListItem(
      selected: selected,
      onTap: archived ? null : () => page._openEditor(existing: entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Drawing(
            asset: _kTagAssets[entry.tag] ?? 'assets/okay.png',
            size: laptop ? 32 : 40,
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
          // Phones archive from inside the entry, away from a slipping thumb.
          if (!archived && laptop)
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
  const _LinedPage({
    required this.open,
    required this.saving,
    required this.onTag,
    required this.onSave,
  });

  final JournalPage open;
  final bool saving;
  final ValueChanged<String> onTag;
  final VoidCallback onSave;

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
      padding: LaptopScope.of(context)
          ? const EdgeInsets.fromLTRB(32, 32, 32, 24)
          : const EdgeInsets.all(16),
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
                    FaceChoice(
                      asset: _kTagAssets[tag]!,
                      label: tag[0].toUpperCase() + tag.substring(1),
                      selected: tag == open.tag,
                      onTap: () => onTag(tag),
                    ),
                ],
              ),
              // Phones give Save a line of its own, under the right thumb.
              Row(
                mainAxisSize: LaptopScope.of(context)
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.end,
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
                    busy: saving,
                    onPressed: onSave,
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

/// Phones: an invitation to write, then the entries month by month.
class _JournalPhone extends StatelessWidget {
  const _JournalPhone({required this.page});

  final _JournalScreenState page;

  @override
  Widget build(BuildContext context) {
    final archived = page._showArchived;
    final entries = archived ? page._archivedEntries : page._activeEntries;
    final months = <DateTime, List<_JournalEntry>>{};
    for (final entry in entries) {
      final date = entry.createdAt;
      months.putIfAbsent(DateTime(date.year, date.month), () => []).add(entry);
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PhoneHeader(
        title: archived ? 'Archived entries' : 'Journal',
        back: archived,
        onBack: archived ? page._toggleArchived : null,
        actions: [
          if (!archived) ...[
            IconButton(
              tooltip: 'Show archived entries',
              onPressed: page._toggleArchived,
              icon: const Icon(Icons.archive_outlined),
            ),
            IconButton(
              tooltip: 'New entry',
              onPressed: page._openEditor,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ],
      ),
      body: Builder(
        builder: (context) => ListView(
          padding: phonePagePadding(context),
          children: [
            if (!archived) _WriteCard(page: page),
            if (page._loading && entries.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: LoadingShapes(),
              )
            else if (entries.isEmpty)
              Padding(
                padding: EdgeInsets.only(top: archived ? 0 : 16),
                child: _JournalNote(page: page),
              ),
            for (final MapEntry(key: month, value: entries) in months.entries)
              Column(
                key: ValueKey(month),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
                    child: LaptopHeading(
                      MaterialLocalizations.of(context).formatMonthYear(month),
                    ),
                  ),
                  GlassContainer(
                    padding: EdgeInsets.zero,
                    child: Folding(
                      children: [
                        for (final (index, entry) in entries.indexed)
                          LinedItem(
                            key: ValueKey(entry.id),
                            first: index == 0,
                            child: Reveal(
                              id: 'journal-${entry.id}',
                              child: _EntryRow(
                                page: page,
                                entry: entry,
                                selected: false,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _WriteCard extends StatelessWidget {
  const _WriteCard({required this.page});

  final _JournalScreenState page;

  @override
  Widget build(BuildContext context) => GlassContainer(
    padding: EdgeInsets.zero,
    child: InkWell(
      onTap: page._openEditor,
      borderRadius: BorderRadius.circular(context.mdRadiusLg),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          spacing: 16,
          children: [
            Drawing(
              asset: 'assets/doodle${page.widget.companionId}.png',
              size: 72,
              ink: true,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "What's on your mind today?",
                    style: laptopStrong(context).copyWith(fontSize: 16),
                  ),
                  Text('Start with a few words.', style: laptopMuted(context)),
                ],
              ),
            ),
            ExcludeSemantics(
              child: Icon(Icons.edit_outlined, color: context.mdMutedText),
            ),
          ],
        ),
      ),
    ),
  );
}
