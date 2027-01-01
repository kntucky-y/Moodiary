part of 'home_screen.dart';

/// Home from 1024px: the day, with the companion beside it.
class _HomeLaptop extends StatelessWidget {
  const _HomeLaptop({required this.home});

  final _HomeScreenState home;

  @override
  Widget build(BuildContext context) {
    final roomy = LaptopScope.roomyOf(context);
    final gap = roomy ? 32.0 : 24.0;
    final tasks = _TasksCard(home: home);
    final journal = _JournalCard(home: home, fill: roomy);

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(gap),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 24,
                    children: [
                      _DayHeader(home: home),
                      Reveal(
                        id: 'laptop-mood',
                        child: _MoodCheckIn(home: home),
                      ),
                      Reveal(
                        id: 'laptop-tasks',
                        child: roomy
                            ? IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: 24,
                                  children: [
                                    Expanded(child: tasks),
                                    Expanded(child: journal),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 24,
                                children: [tasks, journal],
                              ),
                      ),
                      Reveal(
                        id: 'laptop-week',
                        child: _WeekCard(home: home),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: roomy ? 376 : 320,
            child: _CompanionChat(
              companionName: home.widget.companionName,
              companionAsset: home._companionAsset,
              input: home._chatInput,
              docked: true,
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _cardTitle(BuildContext context) => TextStyle(
  fontSize: 16,
  fontWeight: FontWeight.w600,
  color: context.mdPrimaryText,
);

TextStyle _muted(BuildContext context) =>
    TextStyle(fontSize: 14, height: 1.5, color: context.mdMutedText);

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.home});

  final _HomeScreenState home;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 24,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                '${home._greeting}, ${home.widget.userName}',
                style: TextStyle(
                  fontSize: 24,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: context.mdPrimaryText,
                ),
              ),
            ),
            Text(
              MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
              style: _muted(context),
            ),
          ],
        ),
        _DayScore(home: home),
      ],
    );
  }
}

/// Today's points and the streak.
class _DayScore extends StatelessWidget {
  const _DayScore({required this.home});

  final _HomeScreenState home;

  @override
  Widget build(BuildContext context) {
    final strong = _muted(
      context,
    ).copyWith(fontWeight: FontWeight.w600, color: context.mdPrimaryText);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CountUp(
              value: home._moodScore,
              suffix: ' points today',
              style: strong,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                StreakFlame(lit: home._streakLit, size: 24),
                Text(
                  streakLabel(home._streakCount),
                  style: home._streakLit ? strong : _muted(context),
                ),
              ],
            ),
          ],
        ),
        Text(_scoreMessage(home._moodScore), style: _muted(context)),
      ],
    );
  }
}

class _MoodCheckIn extends StatelessWidget {
  const _MoodCheckIn({required this.home, this.withScore = false});

  final _HomeScreenState home;

  /// Phones show the day's points here; laptops show them in the header.
  final bool withScore;

  @override
  Widget build(BuildContext context) {
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text('How are you today?', style: _cardTitle(context)),
          Row(
            spacing: withScore ? 0 : 8,
            children: [
              for (final (index, mood) in _moods.indexed)
                Expanded(
                  child: _MoodChoice(
                    mood: mood,
                    selected: home._selectedMood == index,
                    stepBack:
                        home._selectedMood != null &&
                        home._selectedMood != index,
                    onTap: () => home._selectMood(index),
                  ),
                ),
            ],
          ),
          if (withScore) ...[const Divider(height: 1), _DayScore(home: home)],
        ],
      ),
    );
  }
}

class _MoodChoice extends StatelessWidget {
  const _MoodChoice({
    required this.mood,
    required this.selected,
    required this.stepBack,
    required this.onTap,
  });

  final _Mood mood;
  final bool selected;
  final bool stepBack;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(context.mdRadiusMd);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? context.mdSelected : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              spacing: 8,
              children: [
                MoodFace(
                  asset: mood.asset,
                  size: LaptopScope.of(context) ? 64 : 48,
                  chosen: selected,
                  stepBack: stepBack,
                ),
                // Five names share a phone's width.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      mood.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected
                            ? context.mdPrimaryText
                            : context.mdMutedText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TasksCard extends StatelessWidget {
  const _TasksCard({required this.home});

  final _HomeScreenState home;

  @override
  Widget build(BuildContext context) {
    final tasks = home._todayTasks;
    final done = home._completedStates.where((state) => state).length;
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text("Today's tasks", style: _cardTitle(context)),
              ),
              if (tasks.isNotEmpty)
                Text('$done of ${tasks.length} done', style: _muted(context)),
            ],
          ),
          const SizedBox(height: 12),
          if (home._tasksLoading)
            Row(
              spacing: 12,
              children: [
                const _SmallSpinner(),
                Expanded(
                  child: Text(
                    'Generating personalized tasks...',
                    style: _muted(context),
                  ),
                ),
              ],
            )
          else if (tasks.isEmpty) ...[
            Text(
              'No tasks yet. Refresh this week to get new ones.',
              style: _muted(context),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: LaptopButton(
                label: 'Try again',
                icon: Icons.refresh_rounded,
                onPressed: home._fetchAiInsights,
              ),
            ),
          ] else
            for (final (index, task) in tasks.indexed)
              _TaskRow(
                task: task,
                done: home._completedStates[index],
                onTap: () => home._showTaskDetail(index),
              ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.done, required this.onTap});

  final _MoodTask task;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      checked: done,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.mdLine)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              spacing: 12,
              children: [
                AnimatedContainer(
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: done
                        ? context.mdAccentSoft
                        : context.mdAccentSoft.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: done ? context.mdAccentSoft : context.mdMutedText,
                    ),
                  ),
                  child: done
                      ? DrawnTick(size: 18, color: context.mdOnAccentSoft)
                      : null,
                ),
                Expanded(
                  child: Text(
                    task.title,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: done ? context.mdMutedText : context.mdPrimaryText,
                    ),
                  ),
                ),
                Text('${task.points} points', style: _muted(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalCard extends StatelessWidget {
  const _JournalCard({required this.home, required this.fill});

  final _HomeScreenState home;

  /// Pushes the button to the bottom of a card stretched by its neighbor.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final entry = home._journalPreview;
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Journal', style: _cardTitle(context))),
              if (entry != null)
                Text(
                  MaterialLocalizations.of(
                    context,
                  ).formatShortMonthDay(entry.createdAt),
                  style: _muted(context),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (entry != null)
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => LaptopNav.instance.open(MoodiaryTab.journal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      entry.title.isEmpty ? 'Untitled' : entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.mdPrimaryText,
                      ),
                    ),
                    Text(
                      entry.content,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: _muted(context),
                    ),
                  ],
                ),
              ),
            )
          else if (home._journalLoading)
            Text('Loading entry...', style: _muted(context))
          else
            Text(
              home._journalError != null
                  ? 'Your last entry could not be loaded.'
                  : 'Write your first entry',
              style: _muted(context),
            ),
          if (fill) const Spacer(),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: LaptopButton(
              label: "Write today's entry",
              icon: Icons.edit_outlined,
              primary: true,
              onPressed: () => LaptopNav.instance.shell?.writeEntry(),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.home});

  final _HomeScreenState home;

  @override
  Widget build(BuildContext context) {
    final insights = home._insights;
    final analysis = home._analysis;
    final body = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: context.mdPrimaryText,
    );
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('This week', style: _cardTitle(context))),
              if (home._insightsLoading)
                const _SmallSpinner()
              else
                IconButton(
                  onPressed: home._fetchAiInsights,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  color: context.mdMutedText,
                  tooltip: 'Refresh this week',
                ),
            ],
          ),
          Text(_trendText(insights), style: _muted(context)),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final (index, day) in home._miniCalendarDays.indexed)
                Expanded(
                  child: _DayFace(
                    day: day,
                    today: index == home._miniCalendarDays.length - 1,
                  ),
                ),
            ],
          ),
          if (insights != null && insights.aiMessage.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(insights.aiMessage.trim(), style: body),
          ],
          if (home._insightsError != null) ...[
            const SizedBox(height: 16),
            Text(
              insights == null
                  ? 'We could not load insights yet.'
                  : 'Refresh failed. Showing last saved insights.',
              style: _muted(context),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              LaptopButton(
                label: 'Look at my day',
                onPressed: home._analysisLoading
                    ? null
                    : () => home._fetchMoodAnalysis('day'),
              ),
              LaptopButton(
                label: 'Look at my week',
                onPressed: home._analysisLoading
                    ? null
                    : () => home._fetchMoodAnalysis('week'),
              ),
            ],
          ),
          if (home._analysisLoading) ...[
            const SizedBox(height: 16),
            Row(
              spacing: 12,
              children: [
                const _SmallSpinner(),
                Text('Analyzing your mood...', style: _muted(context)),
              ],
            ),
          ] else if (home._analysisError != null) ...[
            const SizedBox(height: 16),
            Text(home._analysisError!, style: _muted(context)),
          ] else if (analysis != null) ...[
            const SizedBox(height: 16),
            Text(_analysisReflection(analysis), style: body),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: LaptopButton(
                label: 'Open resources',
                onPressed: () => LaptopNav.instance.open(MoodiaryTab.resources),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayFace extends StatelessWidget {
  const _DayFace({required this.day, required this.today});

  final _MiniMoodDay day;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final level = day.moodLevel;
    final mood = level == null ? null : _moods[level.clamp(1, 5) - 1];
    return Semantics(
      label:
          '${today ? 'Today' : day.name}: ${mood?.label ?? 'no mood logged'}',
      excludeSemantics: true,
      child: Column(
        spacing: 8,
        children: [
          Text(
            day.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: today ? FontWeight.w600 : FontWeight.w400,
              color: today ? context.mdPrimaryText : context.mdMutedText,
            ),
          ),
          if (mood != null)
            Drawing(asset: mood.asset, size: 36)
          else
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: context.mdLine, width: 1.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _SmallSpinner extends StatelessWidget {
  const _SmallSpinner();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 16,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: context.mdMutedText,
    ),
  );
}

/// The companion's chat: a panel that is always open on laptops, a sheet on
/// phones.
class _ChatPanel extends StatelessWidget {
  const _ChatPanel({required this.chat});

  final _CompanionChatState chat;

  @override
  Widget build(BuildContext context) {
    final messages = chat._messages;
    final docked = chat.widget.docked;
    final media = MediaQuery.of(context);
    return Material(
      color: docked ? context.mdGlass : Colors.transparent,
      shape: docked
          ? Border(left: BorderSide(color: context.mdLine))
          : const RoundedRectangleBorder(),
      child: Container(
        height: docked ? null : media.size.height * 0.72,
        padding: docked
            ? const EdgeInsets.all(24)
            : EdgeInsets.fromLTRB(
                16,
                8,
                16,
                math.max(media.viewInsets.bottom, media.padding.bottom) + 16,
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 12,
              children: [
                Drawing(asset: chat.widget.companionAsset, size: 64, ink: true),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chat.widget.companionName,
                        style: _cardTitle(context),
                      ),
                      Text('Here whenever you need', style: _muted(context)),
                    ],
                  ),
                ),
                if (!docked)
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: LayoutBuilder(
                builder: (context, panel) => Align(
                  alignment: Alignment.bottomCenter,
                  child: ListView(
                    controller: chat._scroll,
                    shrinkWrap: true,
                    children: [
                      for (final message in messages)
                        SlideIn(
                          key: ObjectKey(message),
                          active: message.isNew,
                          mine: message.isUser,
                          child: _ChatBubble(
                            message: message,
                            maxWidth: panel.maxWidth * 0.85,
                          ),
                        ),
                      if (chat._loading)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TypingDots(
                              label: '${chat.widget.companionName} is writing',
                            ),
                          ),
                        ),
                      if (messages.length <= 1)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final prompt in _CompanionChatState._prompts)
                              LaptopButton(
                                label: prompt,
                                onPressed: () => chat._send(prompt),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: TextField(
                    controller: chat._input,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    onSubmitted: chat._send,
                    // Keeps the cursor in the field after sending.
                    onEditingComplete: () {},
                    style: TextStyle(
                      fontSize: 14,
                      color: context.mdPrimaryText,
                    ),
                    decoration: laptopField(context, hint: 'Say something'),
                  ),
                ),
                LaptopButton(
                  label: 'Send',
                  icon: Icons.send_rounded,
                  primary: true,
                  onPressed: chat._loading
                      ? null
                      : () => chat._send(chat._input.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message, required this.maxWidth});

  final _ChatMessage message;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final mine = message.isUser;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: mine ? context.mdAccentSoft : context.mdSoftFill,
          borderRadius: BorderRadius.circular(context.mdRadiusMd),
        ),
        child: SelectableText(
          message.text,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: mine ? context.mdOnAccentSoft : context.mdPrimaryText,
          ),
        ),
      ),
    );
  }
}
