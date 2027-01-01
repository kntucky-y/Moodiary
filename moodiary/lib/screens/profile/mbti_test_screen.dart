import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../laptop/laptop_nav.dart';
import '../../laptop/laptop_page.dart';
import '../../laptop/laptop_split.dart';
import '../../laptop/laptop_widgets.dart';
import '../../services/auth_service.dart';
import '../../services/session_store.dart';
import '../../theme/moodiary_colors.dart';
import '../../utils/transitions.dart';
import '../../widgets/glass.dart';
import '../app_shell.dart';
import '../companion/companion_screen.dart';

class MbtiTestScreen extends StatefulWidget implements LaptopFullPage {
  final String userName;
  final bool requireCompanionSelection;
  final bool forceHomeOnComplete;
  final int? initialCompanionId;
  final String? initialCompanionName;

  const MbtiTestScreen({
    super.key,
    required this.userName,
    this.requireCompanionSelection = false,
    this.forceHomeOnComplete = false,
    this.initialCompanionId,
    this.initialCompanionName,
  });

  @override
  State<MbtiTestScreen> createState() => _MbtiTestScreenState();
}

class _MbtiQuestion {
  final String dimension;
  final String title;
  final String subtitle;

  const _MbtiQuestion({
    required this.dimension,
    required this.title,
    required this.subtitle,
  });
}

class _MbtiTestScreenState extends State<MbtiTestScreen> {
  static const _scaleLabels = [
    'Strongly disagree',
    'Disagree',
    'Neutral',
    'Agree',
    'Strongly agree',
  ];

  static const _mbtiTypes = [
    'ISTJ',
    'ISFJ',
    'INFJ',
    'INTJ',
    'ISTP',
    'ISFP',
    'INFP',
    'INTP',
    'ESTP',
    'ESFP',
    'ENFP',
    'ENTP',
    'ESTJ',
    'ESFJ',
    'ENFJ',
    'ENTJ',
  ];

  final List<int> _answers = List<int>.filled(_questions.length, 0);
  int _index = 0;
  bool _started = false;
  bool _submitting = false;
  bool _matching = false;
  Map<String, dynamic>? _result;
  String? _error;
  Map<String, dynamic>? _selectedCompanion;

  void _showReferencesDialog() {
    showGlassDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Methodology & References'),
        content: const SingleChildScrollView(
          child: Text(
            'This is an MBTI-style educational assessment built for companion matching in Moodiary. '
            'It is not the official, licensed MBTI instrument.\n\n'
            'Design notes:\n'
            '- 30 Likert-scale items across E/I, S/N, T/F, J/P dimensions.\n'
            '- Deterministic scoring and companion recommendation mapping.\n'
            '- Results are stored as latest type plus test history.\n\n'
            'References used:\n'
            '1. Jung, C. G. (1921). Psychological Types.\n'
            '2. Myers & Briggs Foundation: MBTI Basics — https://www.myersbriggs.org/my-mbti-personality-type/mbti-basics/\n'
            '3. Pittenger, D. J. (2005). Cautionary comments regarding MBTI reliability/validity discussions.\n\n'
            'For implementation details in this project, see docs/mbti_methodology.md.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) {
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = await SessionStore.instance.readUserId() ?? '';
      final token = await SessionStore.instance.readToken() ?? '';
      if (userId.isEmpty || token.isEmpty) {
        throw AuthException(
          'You need to sign in again before taking the MBTI test.',
        );
      }

      final payload = await AuthService.instance.submitMbtiTest(
        userId: userId,
        authToken: token,
        answers: _answers,
      );
      final result = payload['result'] as Map<String, dynamic>? ?? const {};

      await prefs.setString(
        'mbti_latest_type',
        (result['type'] ?? '').toString(),
      );

      if (!mounted) return;
      setState(() {
        _matching = true;
      });

      await Future<void>.delayed(const Duration(milliseconds: 1200));

      if (!mounted) return;
      final suggested =
          (result['suggestedCompanions'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>();
      setState(() {
        _result = result;
        _selectedCompanion = suggested.isNotEmpty ? suggested.first : null;
        _matching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _matching = false;
      });
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _setKnownMbti(String type) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = await SessionStore.instance.readUserId() ?? '';
      final token = await SessionStore.instance.readToken() ?? '';
      if (userId.isEmpty || token.isEmpty) {
        throw AuthException(
          'You need to sign in again before setting your MBTI type.',
        );
      }

      await AuthService.instance.updateUserProfile(
        userId: userId,
        authToken: token,
        mbtiLatestType: type,
      );
      await prefs.setString('mbti_latest_type', type);

      if (!mounted) return;
      if (widget.requireCompanionSelection) {
        unawaited(
          Navigator.of(context).pushAndRemoveUntil(
            FadeSlideRoute(page: CompanionScreen(userName: widget.userName)),
            (_) => false,
          ),
        );
        return;
      }

      _finishWithoutSelection();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  void _showMbtiPicker() {
    showGlassSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LaptopHeading('Your MBTI type'),
              Text(
                'It helps match you with a companion.',
                style: laptopMuted(sheet),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in _mbtiTypes)
                    OutlinedButton(
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        _setKnownMbti(type);
                      },
                      child: Text(type),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseCompanion(Map<String, dynamic> companion) async {
    final prefs = await SharedPreferences.getInstance();
    final companionId = (companion['id'] as num?)?.toInt();
    final companionName = companion['name']?.toString();
    if (companionId == null || companionName == null || companionName.isEmpty) {
      return;
    }

    await prefs.setInt('companion_id', companionId);
    await prefs.setString('companion_name', companionName);

    if (!mounted) return;
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        FadeSlideRoute(
          page: MoodiaryShell(
            userName: widget.userName,
            companionId: companionId,
            companionName: companionName,
            initialTab: MoodiaryTab.home,
          ),
        ),
        (_) => false,
      ),
    );
  }

  void _finishWithoutSelection() {
    if (widget.forceHomeOnComplete &&
        widget.initialCompanionId != null &&
        widget.initialCompanionName != null) {
      Navigator.of(context).pushAndRemoveUntil(
        FadeSlideRoute(
          page: MoodiaryShell(
            userName: widget.userName,
            companionId: widget.initialCompanionId!,
            companionName: widget.initialCompanionName!,
            initialTab: MoodiaryTab.home,
          ),
        ),
        (_) => false,
      );
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _takeLater() async {
    final suggestions =
        (_result?['suggestedCompanions'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final fallback =
        widget.initialCompanionId != null && widget.initialCompanionName != null
        ? <String, dynamic>{
            'id': widget.initialCompanionId,
            'name': widget.initialCompanionName,
          }
        : suggestions.isNotEmpty
        ? suggestions.first
        : <String, dynamic>{'id': 1, 'name': 'Sparky'};

    final companionId = (fallback['id'] as num?)?.toInt() ?? 1;
    final companionName =
        (fallback['name']?.toString().trim().isNotEmpty ?? false)
        ? fallback['name'].toString()
        : 'Sparky';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('companion_id', companionId);
    await prefs.setString('companion_name', companionName);

    if (!mounted) return;
    unawaited(
      Navigator.of(context).pushAndRemoveUntil(
        FadeSlideRoute(
          page: MoodiaryShell(
            userName: widget.userName,
            companionId: companionId,
            companionName: companionName,
            initialTab: MoodiaryTab.home,
          ),
        ),
        (_) => false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) {
      return _buildIntro(context);
    }
    if (_matching) {
      return _buildMatching(context);
    }
    if (_result != null) {
      return _buildResult(context);
    }
    return _buildQuestions(context);
  }

  Widget get _referencesButton => IconButton(
    onPressed: _showReferencesDialog,
    tooltip: 'About this test',
    icon: const Icon(Icons.info_outline_rounded),
  );

  Widget _buildError(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Semantics(
      liveRegion: true,
      child: Text(
        _error!,
        style: laptopMuted(context).copyWith(color: context.mdDanger),
      ),
    ),
  );

  Widget _buildIntro(BuildContext context) {
    return LaptopPage(
      title: 'Personality test',
      actions: [_referencesButton],
      children: [
        LaptopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const LaptopHeading('Find your companion match'),
              const SizedBox(height: 8),
              Text(
                'Answer 30 short statements and we will match you with '
                'companions that fit your result.',
                style: laptopMuted(context),
              ),
              if (_error != null) _buildError(context),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _submitting
                    ? null
                    : () => setState(() => _started = true),
                child: const Text('Start the test'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _submitting ? null : _showMbtiPicker,
                child: const Text('I already know my type'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 12),
          child: LaptopHeading('Who you could meet'),
        ),
        ExcludeSemantics(
          child: GridView.extent(
            maxCrossAxisExtent: 140,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var id = 1; id <= 12; id++)
                GlassContainer(
                  tint: context.mdMoodLight(id % 5),
                  child: Center(
                    child: Drawing(
                      asset: 'assets/doodle$id.png',
                      size: 60,
                      ink: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _next() {
    if (_answers[_index] == 0) {
      setState(() => _error = 'Choose an answer to continue.');
    } else if (_index < _questions.length - 1) {
      setState(() {
        _index += 1;
        _error = null;
      });
    } else {
      _submit();
    }
  }

  Widget _buildQuestions(BuildContext context) {
    final done = _answers.where((a) => a != 0).length;
    final question = _questions[_index];
    final last = _index == _questions.length - 1;

    return LaptopPage(
      title: 'Question ${_index + 1} of ${_questions.length}',
      children: [
        LinearProgressIndicator(
          value: done / _questions.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          color: context.mdAccentText,
          semanticsLabel: 'Questions answered',
        ),
        const SizedBox(height: 16),
        LaptopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  question.title,
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: context.mdPrimaryText,
                  ),
                ),
              ),
              Text(question.subtitle, style: laptopMuted(context)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassContainer(
          padding: EdgeInsets.zero,
          child: RadioGroup<int>(
            groupValue: _answers[_index],
            onChanged: (value) => setState(() {
              _answers[_index] = value!;
              _error = null;
            }),
            child: Column(
              children: [
                for (final (i, label) in _scaleLabels.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  RadioListTile<int>(
                    value: i + 1,
                    selected: _answers[_index] == i + 1,
                    selectedTileColor: context.mdSelected,
                    activeColor: context.mdPrimaryText,
                    title: Text(label),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_error != null) _buildError(context),
        const SizedBox(height: 24),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _index == 0 || _submitting
                    ? null
                    : () => setState(() {
                        _index -= 1;
                        _error = null;
                      }),
                child: const Text('Previous'),
              ),
            ),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : _next,
                child: _submitting
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(last ? 'See my result' : 'Next'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMatching(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LaptopCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'Finding companions that suit you...',
                  textAlign: TextAlign.center,
                  style: laptopMuted(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResult(BuildContext context) {
    final type = '${_result!['type'] ?? 'Unknown'}';
    final suggested =
        (_result!['suggestedCompanions'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final choosing = widget.requireCompanionSelection;

    return LaptopPage(
      title: 'Your result',
      actions: [_referencesButton],
      children: [
        LaptopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your MBTI type', style: laptopMuted(context)),
              Text(
                type,
                style: TextStyle(
                  fontSize: 44,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: context.mdPrimaryText,
                ),
              ),
            ],
          ),
        ),
        if (suggested.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
            child: LaptopHeading(
              choosing ? 'Choose your companion' : 'Companions that suit you',
            ),
          ),
          GlassContainer(
            padding: EdgeInsets.zero,
            child: RadioGroup<Map<String, dynamic>>(
              groupValue: _selectedCompanion,
              onChanged: (value) => setState(() => _selectedCompanion = value),
              child: Column(
                children: [
                  for (final (i, companion) in suggested.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    _buildCompanion(context, companion, choosing),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        if (choosing) ...[
          FilledButton(
            onPressed: _selectedCompanion == null
                ? null
                : () => _chooseCompanion(_selectedCompanion!),
            child: const Text('Get started'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _takeLater,
            child: const Text('Choose later'),
          ),
        ] else
          FilledButton(
            onPressed: _finishWithoutSelection,
            child: Text(widget.forceHomeOnComplete ? 'Go to Home' : 'Done'),
          ),
      ],
    );
  }

  Widget _buildCompanion(
    BuildContext context,
    Map<String, dynamic> companion,
    bool choosing,
  ) {
    final drawing = Drawing(
      asset: 'assets/doodle${companion['id']}.png',
      size: 44,
      ink: true,
    );
    final name = Text('${companion['name'] ?? 'Companion'}');
    final text = Text('${companion['description'] ?? ''}');
    return choosing
        ? RadioListTile<Map<String, dynamic>>(
            value: companion,
            selected: _selectedCompanion == companion,
            selectedTileColor: context.mdSelected,
            activeColor: context.mdPrimaryText,
            controlAffinity: ListTileControlAffinity.trailing,
            secondary: drawing,
            title: name,
            subtitle: text,
          )
        : ListTile(leading: drawing, title: name, subtitle: text);
  }
}

const List<_MbtiQuestion> _questions = [
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I feel energized after spending time with many people.',
    subtitle:
        'Extraversion is about drawing energy from interaction, while introversion is about recharging through quieter reflection.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I prefer to process my thoughts alone before speaking.',
    subtitle:
        'Introversion often shows up as needing a private moment to organize thoughts before sharing them.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I usually start conversations in group settings.',
    subtitle:
        'Extraversion tends to feel natural in active, social settings where interaction keeps the energy moving.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'Quiet time is essential for me after social events.',
    subtitle:
        'Introversion often means recovery happens after the social energy is spent.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I think better by talking ideas out loud.',
    subtitle:
        'Extraversion can show up as thinking through ideas in conversation instead of in silence.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I often keep my reactions private at first.',
    subtitle:
        'Introversion can look like holding reactions inside until they feel fully formed.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I enjoy meeting new people more than revisiting familiar plans.',
    subtitle:
        'Extraversion often prefers fresh social energy and new connections.',
  ),
  _MbtiQuestion(
    dimension: 'E/I',
    title: 'I prefer deep one-on-one talks over lively group conversations.',
    subtitle:
        'Introversion often favors fewer, deeper interactions over many simultaneous ones.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I trust concrete facts more than hunches.',
    subtitle:
        'Sensing focuses on what is observable and grounded in present reality.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I enjoy imagining future possibilities beyond present reality.',
    subtitle:
        'Intuition looks for patterns, meanings, and what could happen next.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I focus on what is practical right now.',
    subtitle: 'Sensing tends to favor immediate facts and concrete next steps.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I often notice hidden patterns and meanings.',
    subtitle:
        'Intuition often connects details into something bigger than the obvious facts.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I prefer clear instructions over open-ended exploration.',
    subtitle:
        'Sensing usually feels better when expectations are defined and specific.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I am drawn to ideas that challenge conventional thinking.',
    subtitle:
        'Intuition often enjoys novelty, abstraction, and unconventional possibilities.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I remember details of past experiences easily.',
    subtitle: 'Sensing tends to retain concrete details and lived examples.',
  ),
  _MbtiQuestion(
    dimension: 'S/N',
    title: 'I naturally connect separate ideas into a bigger picture.',
    subtitle:
        'Intuition is often about joining pieces into a broader meaning or pattern.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I make decisions by weighing objective logic first.',
    subtitle:
        'Thinking prioritizes consistency, analysis, and objective criteria.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I consider personal values before making final decisions.',
    subtitle:
        'Feeling often weighs people impact, empathy, and personal values strongly.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I can separate criticism of ideas from criticism of people.',
    subtitle:
        'Thinking tends to keep the discussion on the idea, not the person.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I avoid choices that may hurt relationships unnecessarily.',
    subtitle:
        'Feeling often tries to preserve connection and mutual care when deciding.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I prefer clear criteria over emotional impressions.',
    subtitle:
        'Thinking usually feels best when decisions can be explained logically.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I value empathy as much as accuracy in tough conversations.',
    subtitle: 'Feeling balances facts with the human impact of the message.',
  ),
  _MbtiQuestion(
    dimension: 'T/F',
    title: 'I prioritize fairness through consistent rules.',
    subtitle:
        'Thinking often leans on principles that stay consistent across situations.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I prefer planning ahead instead of improvising at the last minute.',
    subtitle:
        'Judging tends to like structure, preparation, and clear outcomes.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I like keeping options open until the final moment.',
    subtitle:
        'Perceiving often feels better when there is room to adapt later.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I feel better once decisions are settled.',
    subtitle:
        'Judging usually prefers closure instead of unresolved possibilities.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I enjoy adapting as new information appears.',
    subtitle: 'Perceiving often stays flexible as circumstances change.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I usually create structure before starting a task.',
    subtitle: 'Judging often likes a plan before action begins.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I work best in flexible environments with minimal constraints.',
    subtitle: 'Perceiving often prefers a looser, more adaptable pace.',
  ),
  _MbtiQuestion(
    dimension: 'J/P',
    title: 'I keep to-do lists and schedules consistently.',
    subtitle: 'Judging often uses routines and lists to stay organized.',
  ),
];
