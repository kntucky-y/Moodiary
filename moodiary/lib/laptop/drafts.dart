import 'package:flutter/widgets.dart';

/// Text people are still writing. It is kept in memory only, until the page is
/// closed or they log out.
abstract final class Drafts {
  /// Unsent messages and comments, by what they answer.
  static final Map<String, String> texts = {};

  /// The open journal page.
  static JournalPage? journal;

  static bool get unsavedJournal => journal?.unsaved ?? false;

  static void clear() {
    texts.clear();
    journal = null;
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
