import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Text people are still writing. It is kept in memory only, until the page is
/// closed or they log out.
abstract final class Drafts {
  /// Unsent messages and comments, by what they answer.
  static final Map<String, String> texts = {};

  /// The open journal page.
  static JournalPage? journal;

  /// The day whose mood is open in Calendar.
  static MoodDraft? mood;

  static bool get unsavedJournal => journal?.unsaved ?? false;
  static bool get unsavedMood => mood?.unsaved ?? false;
  static bool get unsaved => unsavedJournal || unsavedMood;

  static void clear() {
    texts.clear();
    journal = null;
    mood = null;
  }
}

/// A text field's content that is kept in [Drafts] until it is sent.
class DraftController extends TextEditingController {
  DraftController(this.draftKey) : super(text: Drafts.texts[draftKey]) {
    addListener(_keep);
  }

  final String draftKey;

  void _keep() {
    if (text.isEmpty) {
      Drafts.texts.remove(draftKey);
    } else {
      Drafts.texts[draftKey] = text;
    }
  }
}

/// A journal page that is open for writing.
class JournalPage {
  JournalPage({
    this.entryId,
    DateTime? date,
    String title = '',
    String content = '',
    this.tag = 'okay',
  }) : date = date ?? DateTime.now(),
       title = TextEditingController(text: title),
       content = TextEditingController(text: content) {
    markSaved(written);
  }

  /// Null until the page is saved for the first time.
  String? entryId;
  final DateTime date;
  final TextEditingController title;
  final TextEditingController content;
  String tag;
  late (String, String, String) _saved;

  /// What is on the page now.
  (String, String, String) get written => (title.text, content.text, tag);

  bool get unsaved => written != _saved;

  /// Takes what was sent, since people keep typing while it saves.
  void markSaved((String, String, String) sent) => _saved = sent;
}

/// A day's mood and activities while they are being chosen.
class MoodDraft {
  MoodDraft(this.day, {this.level = 0, Iterable<String> activities = const []})
    : activities = {...activities} {
    markSaved(chosen);
  }

  final DateTime day;

  /// From 1 to 5, or 0 until a mood is chosen.
  int level;
  final Set<String> activities;
  late (int, Set<String>) _saved;

  /// What is chosen now.
  (int, Set<String>) get chosen => (level, {...activities});

  bool get unsaved => level != _saved.$1 || !setEquals(activities, _saved.$2);

  /// Takes what was sent, since people keep choosing while it saves.
  void markSaved((int, Set<String>) sent) => _saved = sent;
}
