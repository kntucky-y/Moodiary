// Port of backend/utils/mbti.js so the demo scores the quiz exactly as the
// API did. See moodiary/docs/mbti_methodology.md for the method.

const _questions = <(String, bool)>[
  ('EI', false),
  ('EI', true),
  ('EI', false),
  ('EI', true),
  ('EI', false),
  ('EI', true),
  ('EI', false),
  ('EI', true),
  ('SN', false),
  ('SN', true),
  ('SN', false),
  ('SN', true),
  ('SN', false),
  ('SN', true),
  ('SN', false),
  ('SN', true),
  ('TF', false),
  ('TF', true),
  ('TF', false),
  ('TF', true),
  ('TF', false),
  ('TF', true),
  ('TF', false),
  ('JP', false),
  ('JP', true),
  ('JP', false),
  ('JP', true),
  ('JP', false),
  ('JP', true),
  ('JP', false),
];

const mbtiTypes = <String>{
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
};

const companionNames = <int, String>{
  1: 'Sparky',
  2: 'Gloomy Gus',
  3: 'Zen',
  4: 'Rory',
  5: 'Anxie',
  6: 'Joy',
  7: 'Dreamer',
  8: 'Witty',
  9: 'Braveheart',
  10: 'Curio',
  11: 'Grumbles',
  12: 'Shylo',
};

const _companionDescriptions = <int, String>{
  1: 'An energetic and cheerful friend who helps you celebrate small wins.',
  2: 'A thoughtful listener who validates heavy emotions with empathy.',
  3: 'A calm, grounding companion focused on clarity and presence.',
  4: 'A protective and fiery supporter who channels strong emotions productively.',
  5: 'A gentle worrier who helps you handle uncertainty with care.',
  6: 'A bubbly mood-lifter with contagious optimism.',
  7: 'An imaginative companion who supports reflection and rest.',
  8: 'A clever guide that uses humor and perspective shifts.',
  9: 'A courageous ally that encourages action despite fear.',
  10: 'A curious explorer who helps you learn and experiment.',
  11: 'A grumpy-softie who gives space to vent and recover.',
  12: 'A reserved friend who values quiet support and gentle pacing.',
};

const _mbtiToCompanions = <String, List<int>>{
  'ISTJ': [3, 9, 12],
  'ISFJ': [12, 2, 3],
  'INFJ': [3, 7, 12],
  'INTJ': [3, 10, 8],
  'ISTP': [9, 10, 11],
  'ISFP': [7, 12, 6],
  'INFP': [7, 2, 12],
  'INTP': [10, 8, 3],
  'ESTP': [1, 9, 8],
  'ESFP': [6, 1, 8],
  'ENFP': [6, 7, 10],
  'ENTP': [8, 10, 1],
  'ESTJ': [9, 1, 3],
  'ESFJ': [6, 2, 1],
  'ENFJ': [6, 9, 3],
  'ENTJ': [9, 10, 1],
};

class MbtiResult {
  const MbtiResult(this.type, this.scores);

  final String type;
  final Map<String, int> scores;

  List<int> get suggestedCompanionIds =>
      _mbtiToCompanions[type] ?? const [3, 6, 12];

  List<Map<String, dynamic>> get suggestedCompanions => [
    for (final id in suggestedCompanionIds)
      {
        'id': id,
        'name': companionNames[id],
        'description': _companionDescriptions[id],
      },
  ];
}

/// Returns an error message for invalid answers, as the API's 400 did.
String? validateMbtiAnswers(Object? answers) {
  if (answers is! List || answers.length != _questions.length) {
    return 'Answers must contain exactly 30 items';
  }
  final invalid = answers.any(
    (value) => value is! int || value < 1 || value > 5,
  );
  return invalid ? 'Each answer must be an integer from 1 to 5' : null;
}

MbtiResult scoreMbti(List<int> answers) {
  final scores = {
    'E': 0,
    'I': 0,
    'S': 0,
    'N': 0,
    'T': 0,
    'F': 0,
    'J': 0,
    'P': 0,
  };
  for (var i = 0; i < _questions.length; i++) {
    final (dimension, reverse) = _questions[i];
    final normalized = reverse ? 6 - answers[i] : answers[i];
    final first = dimension[0];
    final second = dimension[1];
    scores[first] = scores[first]! + normalized;
    scores[second] = scores[second]! + (6 - normalized);
  }
  String pick(String a, String b) => scores[a]! >= scores[b]! ? a : b;
  final type =
      '${pick('E', 'I')}${pick('S', 'N')}${pick('T', 'F')}${pick('J', 'P')}';
  return MbtiResult(type, scores);
}
