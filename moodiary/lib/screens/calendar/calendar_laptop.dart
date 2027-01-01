part of 'calendar_screen.dart';

String _monthDay(DateTime day) => '${_monthNames[day.month - 1]} ${day.day}';

/// A month of faces beside the chosen day.
class _CalendarLaptop extends StatelessWidget {
  const _CalendarLaptop({required this.page});

  final _CalendarScreenState page;

  @override
  Widget build(BuildContext context) {
    final open = Drafts.mood ??= page._draftFor(
      DateUtils.dateOnly(DateTime.now()),
    );
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: FocusTraversalGroup(
              child: page._loading
                  ? const LoadingShapes(
                      padding: EdgeInsets.fromLTRB(32, 24, 32, 48),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MonthBar(page: page),
                          const SizedBox(height: 16),
                          Reveal(
                            id: 'laptop-month',
                            child: _MonthOfFaces(page: page, open: open.day),
                          ),
                          const SizedBox(height: 32),
                          _TrendCard(page: page),
                        ],
                      ),
                    ),
            ),
          ),
          SizedBox(
            width: LaptopScope.roomyOf(context) ? 400 : 336,
            child: FocusTraversalGroup(
              child: Material(
                color: context.mdGlass,
                shape: Border(left: BorderSide(color: context.mdLine)),
                child: _DayPanel(
                  key: ValueKey(open.day),
                  page: page,
                  open: open,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.page});

  final _CalendarScreenState page;

  @override
  Widget build(BuildContext context) {
    final month = page._displayMonth;
    final now = DateTime.now();
    final logged = page._logs.values
        .where(
          (log) =>
              log.moodLevel != null &&
              log.dateKey.startsWith(_toDateKey(month).substring(0, 7)),
        )
        .length;
    Widget button(String label, IconData icon, VoidCallback? onPressed) =>
        IconButton(
          onPressed: onPressed,
          tooltip: label,
          icon: Icon(icon, size: 20),
        );
    return Row(
      spacing: 4,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  '${_monthNames[month.month - 1]} ${month.year}',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: context.mdPrimaryText,
                  ),
                ),
              ),
              Text(
                '$logged ${logged == 1 ? 'day' : 'days'} logged',
                style: laptopMuted(context),
              ),
            ],
          ),
        ),
        button(
          'Previous month',
          Icons.chevron_left_rounded,
          () => page._showMonth(DateTime(month.year, month.month - 1)),
        ),
        button(
          'This month',
          Icons.today_outlined,
          DateUtils.isSameMonth(month, now)
              ? null
              : () => page._showMonth(DateTime(now.year, now.month)),
        ),
        button(
          'Next month',
          Icons.chevron_right_rounded,
          () => page._showMonth(DateTime(month.year, month.month + 1)),
        ),
      ],
    );
  }
}

class _MonthOfFaces extends StatelessWidget {
  const _MonthOfFaces({required this.page, this.open});

  final _CalendarScreenState page;

  /// The day beside the month on laptops.
  final DateTime? open;

  static const _weekDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final month = page._displayMonth;
    final today = DateUtils.dateOnly(DateTime.now());
    final blanks = month.weekday % 7; // Sun=0
    final laptop = LaptopScope.of(context);
    return Column(
      spacing: 8,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final day in _weekDays)
                Expanded(
                  child: Text(
                    day,
                    textAlign: TextAlign.center,
                    style: laptopMuted(context).copyWith(fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: laptop ? 96 : 68,
            crossAxisSpacing: laptop ? 4 : 0,
            mainAxisSpacing: 4,
          ),
          itemCount: blanks + DateUtils.getDaysInMonth(month.year, month.month),
          itemBuilder: (context, index) {
            if (index < blanks) return const SizedBox.shrink();
            final day = DateTime(month.year, month.month, index - blanks + 1);
            return _DayCell(
              day: day,
              log: page._logs[_toDateKey(day)],
              selected: DateUtils.isSameDay(day, open),
              today: day == today,
              onTap: day.isAfter(today)
                  ? null
                  : laptop
                  ? () => page._chooseDay(day)
                  : () => page._openDaySheet(page._draftFor(day)),
            );
          },
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.log,
    required this.selected,
    required this.today,
    required this.onTap,
  });

  final DateTime day;
  final _MoodLog? log;
  final bool selected;
  final bool today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final log = this.log;
    final level = log?.moodLevel;
    final corners = BorderRadius.circular(context.mdRadiusMd);
    final size = LaptopScope.of(context) ? 48.0 : 32.0;
    final date = _monthDay(day);
    final what = onTap == null
        ? ''
        : log == null
        ? ', nothing logged'
        : ', ${level == null ? 'tasks only' : _moodLabels[level - 1]}'
              ', score ${log.score}';
    return Semantics(
      label: '${today ? 'Today, ' : ''}$date$what',
      button: true,
      enabled: onTap != null,
      selected: selected,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: corners,
        focusColor: Colors.transparent,
        child: FocusRing(
          radius: context.mdRadiusMd,
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? context.mdGlass : null,
              borderRadius: corners,
              border: Border.all(
                width: 1.5,
                color: selected ? context.mdPrimaryText : Colors.transparent,
              ),
            ),
            child: Opacity(
              opacity: onTap == null ? 0.5 : 1,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  if (level != null)
                    Drawing(asset: _moodAssets[level - 1], size: size)
                  else
                    _EmptyFace(size: size, score: log?.score),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: today
                        ? BoxDecoration(
                            color: context.mdAccentSoft,
                            borderRadius: corners,
                          )
                        : null,
                    child: Text(
                      '${day.day}',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        fontWeight: today || selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: today
                            ? context.mdOnAccentSoft
                            : selected
                            ? context.mdPrimaryText
                            : context.mdMutedText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A day without a mood. [score] is there when only tasks were finished.
class _EmptyFace extends StatelessWidget {
  const _EmptyFace({required this.size, this.score});

  final double size;
  final int? score;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        width: 1.5,
        color: score == null ? context.mdLine : context.mdMutedText,
      ),
    ),
    child: score == null
        ? null
        : Text(
            '$score',
            style: laptopStrong(
              context,
            ).copyWith(height: 1, fontSize: size < 40 ? 12 : 14),
          ),
  );
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.page});

  final _CalendarScreenState page;

  @override
  Widget build(BuildContext context) {
    final logs = page._trendLogs;
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LaptopHeading('Mood trend'),
          Text('Your score over the last 30 days', style: laptopMuted(context)),
          const SizedBox(height: 16),
          if (logs.isEmpty)
            Text('Log a mood to start your trend.', style: laptopMuted(context))
          else
            SizedBox(
              height: 176,
              child: LineChart(
                page
                    ._trendData(logs, context.mdMutedText, 20)
                    .copyWith(
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => context.mdPrimaryText,
                          getTooltipItems: (spots) => [
                            for (final spot in spots)
                              LineTooltipItem(
                                '${spot.y.round()}',
                                TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: context.mdScaffold,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The chosen day, ready to log or change.
class _DayPanel extends StatefulWidget {
  const _DayPanel({super.key, required this.page, required this.open});

  final _CalendarScreenState page;
  final MoodDraft open;

  @override
  State<_DayPanel> createState() => _DayPanelState();
}

class _DayPanelState extends State<_DayPanel> {
  bool _showAll = false;
  bool _failed = false;
  String _search = '';

  // The sheet on phones is not below the page, so both have to rebuild.
  void _change(VoidCallback change) =>
      setState(() => widget.page._changeDraft(change));

  Future<void> _save() async {
    final saving = widget.page._saveDraft();
    setState(() => _failed = false);
    final saved = await saving;
    if (!mounted) return;
    if (saved && !LaptopScope.of(context)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _failed = !saved);
    }
  }

  Widget _chip(String name) {
    final chosen = widget.open.activities;
    return FilterChip(
      label: Text(name),
      selected: chosen.contains(name),
      onSelected: (on) =>
          _change(() => on ? chosen.add(name) : chosen.remove(name)),
    );
  }

  List<Widget> _allActivities() {
    final groups = <String, List<String>>{};
    for (final activity in _allActivitiesMatching(_search)) {
      groups.putIfAbsent(activity.category, () => []).add(activity.name);
    }
    return [
      TextField(
        autofocus: true,
        onChanged: (text) => setState(() => _search = text),
        style: TextStyle(fontSize: 14, color: context.mdPrimaryText),
        decoration: laptopField(
          context,
          hint: 'Search activities',
          suffixIcon: const Icon(Icons.search_rounded, size: 20),
        ),
      ),
      if (groups.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text('No activity matches.', style: laptopMuted(context)),
        ),
      for (final MapEntry(key: category, value: names) in groups.entries) ...[
        const SizedBox(height: 16),
        Text(category, style: laptopMuted(context)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final name in names) _chip(name)],
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.open;
    final level = open.level;
    final log = widget.page._logs[_toDateKey(open.day)];
    final fromTasks = log == null
        ? 0
        : log.moodLevel == null
        ? log.score
        : log.score - log.moodScore;
    final score = _scoreOf(open) + fromTasks;
    final today = DateUtils.isSameDay(open.day, DateTime.now());
    final laptop = LaptopScope.of(context);
    final side = laptop ? 24.0 : 16.0;
    return Column(
      mainAxisSize: laptop ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          fit: laptop ? FlexFit.tight : FlexFit.loose,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, laptop ? 24 : 8, side, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  spacing: 16,
                  children: [
                    AnimatedSwitcher(
                      duration: reduceMotion(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      switchInCurve: kRevealCurve,
                      child: level == 0
                          ? const _EmptyFace(size: 72)
                          : Drawing(
                              key: ValueKey(level),
                              asset: _moodAssets[level - 1],
                              size: 72,
                            ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              level == 0
                                  ? 'No mood yet'
                                  : _moodLabels[level - 1],
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: context.mdPrimaryText,
                              ),
                            ),
                          ),
                          Text(
                            '${today ? 'Today, ' : ''}'
                            '${_monthDay(open.day)}',
                            style: laptopMuted(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                LaptopHeading(
                  today ? 'How are you today?' : 'How was this day?',
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final (index, label) in _moodLabels.indexed)
                      FaceChoice(
                        asset: _moodAssets[index],
                        label: label,
                        selected: level == index + 1,
                        stepBack: level != 0 && level != index + 1,
                        size: 44,
                        onTap: () => _change(() => open.level = index + 1),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Expanded(child: LaptopHeading('What did you do?')),
                    IconButton(
                      onPressed: () => setState(() {
                        _showAll = !_showAll;
                        _search = '';
                      }),
                      tooltip: _showAll
                          ? 'Show fewer activities'
                          : 'Show all activities',
                      icon: Icon(
                        _showAll
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_showAll)
                  ..._allActivities()
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final name in {
                        ..._commonActivityNames,
                        ...open.activities,
                      })
                        _chip(name),
                    ],
                  ),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.mdLine)),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              side,
              16,
              side,
              math.max(MediaQuery.paddingOf(context).bottom, 8) + 16,
            ),
            child: Row(
              spacing: 16,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: 'Score $score',
                          style: laptopStrong(context),
                          children: [
                            if (open.unsaved || fromTasks > 0)
                              TextSpan(
                                text: _failed
                                    ? '  Could not save. Try again.'
                                    : open.unsaved
                                    ? '  Not saved yet'
                                    : '  $fromTasks from tasks',
                                style: laptopMuted(context),
                              ),
                          ],
                        ),
                      ),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: (score / 60).clamp(0.0, 1.0),
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          backgroundColor: context.mdSoftFill,
                          color: _scoreBarColor(score),
                        ),
                      ),
                    ],
                  ),
                ),
                LaptopButton(
                  label: 'Save mood',
                  icon: Icons.check_rounded,
                  primary: true,
                  busy: widget.page._saving,
                  onPressed: level == 0 || !open.unsaved ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
