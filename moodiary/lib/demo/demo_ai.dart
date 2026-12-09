import 'dart:math';

import 'demo_store.dart';

/// On-device stand-in for the Groq calls the API made. It reads the same
/// signals the prompts did (recent moods, activities, journal tags and the
/// message itself) and answers in the same short, persona-flavoured format,
/// so the AI features keep working with no key and no server.

enum _Feeling {
  crisis,
  sad,
  lonely,
  anxious,
  stressed,
  angry,
  tired,
  happy,
  thanks,
  greeting,
  askCompanion,
  bored,
  neutral,
}

const _negative = {
  _Feeling.sad,
  _Feeling.lonely,
  _Feeling.anxious,
  _Feeling.stressed,
  _Feeling.angry,
  _Feeling.tired,
};
const _positive = {
  _Feeling.happy,
  _Feeling.thanks,
  _Feeling.greeting,
  _Feeling.askCompanion,
};

const _crisisPhrases = [
  'suicide',
  'suicidal',
  'kill myself',
  'end my life',
  'want to die',
  'self harm',
  'self-harm',
  'hurt myself',
  'no reason to live',
];

const _keywords = <_Feeling, List<String>>{
  _Feeling.sad: [
    'sad',
    'down',
    'cry',
    'crying',
    'depressed',
    'empty',
    'hurt',
    'heartbroken',
    'miss',
    'upset',
    'awful',
    'terrible',
    'bad day',
    'hopeless',
    'low',
  ],
  _Feeling.lonely: [
    'lonely',
    'alone',
    'no one',
    'nobody',
    'isolated',
    'left out',
  ],
  _Feeling.anxious: [
    'anxious',
    'anxiety',
    'worried',
    'worry',
    'nervous',
    'panic',
    'scared',
    'overthinking',
    'afraid',
    'fear',
    'uneasy',
  ],
  _Feeling.stressed: [
    'stress',
    'stressed',
    'overwhelmed',
    'deadline',
    'too much',
    'pressure',
    'busy',
    'exam',
    'swamped',
    'behind',
  ],
  _Feeling.angry: [
    'angry',
    'mad',
    'furious',
    'annoyed',
    'frustrated',
    'irritated',
    'hate',
    'pissed',
    'unfair',
    'rage',
  ],
  _Feeling.tired: [
    'tired',
    'exhausted',
    'sleepy',
    'drained',
    "can't sleep",
    'cant sleep',
    'insomnia',
    'burnt out',
    'burned out',
    'burnout',
    'no energy',
  ],
  _Feeling.happy: [
    'happy',
    'great',
    'good',
    'amazing',
    'excited',
    'awesome',
    'proud',
    'glad',
    'fun',
    'love',
    'wonderful',
    'better',
    'calm',
    'relaxed',
    'grateful',
  ],
  _Feeling.thanks: ['thank', 'thanks', 'thx', 'appreciate'],
  _Feeling.greeting: [
    'hi',
    'hello',
    'hey',
    'good morning',
    'good evening',
    'good afternoon',
    'yo',
    'hiya',
  ],
  _Feeling.askCompanion: [
    'how are you',
    'how about you',
    'what about you',
    'who are you',
    "how's it going",
    'hows it going',
  ],
  _Feeling.bored: ['bored', 'boring', 'nothing to do'],
};

const _topics = <String, List<String>>{
  'work': ['work', 'job', 'boss', 'meeting', 'office', 'shift', 'coworker'],
  'school': [
    'exam',
    'school',
    'class',
    'study',
    'studying',
    'homework',
    'test',
    'uni',
    'college',
  ],
  'sleep': ['sleep', 'insomnia', 'nap', 'bed', 'night'],
  'family': ['family', 'mum', 'mom', 'dad', 'parent', 'sister', 'brother'],
  'relationship': [
    'partner',
    'boyfriend',
    'girlfriend',
    'breakup',
    'broke up',
    'date',
    'crush',
  ],
  'friends': ['friend', 'friends', 'friendship'],
  'health': ['sick', 'ill', 'headache', 'pain', 'doctor'],
  'money': ['money', 'rent', 'bills', 'debt', 'budget'],
};

const _cores = <_Feeling, List<String>>{
  _Feeling.sad: [
    "It makes sense to feel low when things pile up, and you don't have to fix it all tonight.",
    "Feeling sad doesn't mean you're doing anything wrong; it means something matters to you.",
    "That sounds heavy, and I'm glad you said it out loud instead of carrying it alone.",
    'Some days are just grey, and being gentle with yourself still counts as doing something.',
  ],
  _Feeling.lonely: [
    'Feeling lonely can sting even when people are around, and reaching out here was a good first step.',
    "You're less alone than it feels right now, even if that's hard to believe tonight.",
    "Loneliness usually means you're craving real connection, which is a very human thing.",
  ],
  _Feeling.anxious: [
    'Anxiety loves worst-case stories, but one slow breath can turn the volume down a little.',
    'Let us come back to right now: feel your feet on the floor and breathe out slowly.',
    "Worry is exhausting, and it's okay to take things one small piece at a time.",
  ],
  _Feeling.stressed: [
    "That's a lot on your plate, so let's pick just one small thing to do next.",
    "Stress shrinks the world down to a to-do list, but you're allowed a short pause too.",
    "You don't have to do it all at once: one step, a breather, then the next.",
  ],
  _Feeling.angry: [
    "That frustration sounds valid, and it's okay to feel it before deciding what to do with it.",
    "Anger often means a line got crossed, and that's worth paying attention to.",
    'Let some of that heat out safely first, like a brisk walk or writing it all down.',
  ],
  _Feeling.tired: [
    'Running on empty is hard, and rest is a real need, not a reward you have to earn.',
    'Your body might be asking for a slower pace today, and that is worth listening to.',
    'Tired days call for small goals and maybe an early night.',
  ],
  _Feeling.happy: [
    "I love hearing that, and it's worth pausing to really enjoy it.",
    'That is a lovely win, and you deserve to soak it up.',
    'Moments like this are worth noting so you can come back to them on harder days.',
  ],
  _Feeling.thanks: [
    "Anytime, I'm always glad to be here with you.",
    "You're so welcome; talking with you is the best part of my day.",
  ],
  _Feeling.askCompanion: [
    "I'm doing well, especially now that you're here.",
    "I'm good, thanks for asking, but I'd much rather hear about you.",
  ],
  _Feeling.bored: [
    'Boredom can be a little nudge to try something new, even something tiny.',
    'A bored brain is sometimes a rested brain looking for a spark.',
  ],
  _Feeling.neutral: [
    "Thanks for sharing that with me, I'm listening.",
    "That's interesting; tell me a little more about how it felt.",
    "I hear you, and I'm curious what's been on your mind most today.",
  ],
};

const _topicCores = <String, String>{
  'work': 'Work can take up so much space in your head, even after hours.',
  'school': 'Exams and deadlines can make everything feel urgent at once.',
  'sleep':
      'Sleep touches everything, so a calmer wind-down tonight could really help.',
  'family':
      'Family stuff can be complicated precisely because it matters so much.',
  'relationship':
      "Relationships stir up big feelings, and it's okay to take time to sort them out.",
  'friends':
      'Friendships can lift us up or weigh on us, sometimes in the same week.',
  'health': 'Your body is asking for care right now, so go easy on yourself.',
  'money': 'Money worries are stressful because they touch everything else.',
};

class _Persona {
  const _Persona({
    required this.positive,
    required this.negative,
    required this.neutral,
    required this.closers,
  });

  final List<String> positive;
  final List<String> negative;
  final List<String> neutral;
  final List<String> closers;
}

const _personas = <String, _Persona>{
  'Sparky': _Persona(
    positive: ['Yes!', 'Ooh, I love this!', 'Woohoo!'],
    negative: ['Oh, friend.', "Hey, I've got you.", 'Aw, okay.'],
    neutral: ['Hey hey!', 'Ooh, tell me!'],
    closers: [
      "What's one tiny thing we can celebrate today?",
      'Want to find a small bright spot together?',
      'What made you smile even a little?',
    ],
  ),
  'Gloomy Gus': _Persona(
    positive: ["That's really nice to hear.", 'Oh, that warms me up.'],
    negative: ["I'm here.", 'Mm, I hear you.', "That's a lot to hold."],
    neutral: ['Hello, friend.', "I'm listening."],
    closers: [
      'Do you want to tell me more about it?',
      'What part feels heaviest right now?',
      'Would it help to just sit with it for a moment?',
    ],
  ),
  'Zen': _Persona(
    positive: ['How lovely.', 'Wonderful.'],
    negative: [
      'Breathe with me for a second.',
      "Let's slow down together.",
      'I hear you.',
    ],
    neutral: ['Welcome back.', 'Hello.'],
    closers: [
      'What do you notice in your body right now?',
      'Can you name one thing you can see and one you can hear?',
      'What would feel peaceful for the next ten minutes?',
    ],
  ),
  'Rory': _Persona(
    positive: ['Now that is what I like to hear!', 'Heck yes!'],
    negative: [
      'Nobody gets to make you feel small.',
      "I'm in your corner.",
      'Okay, I hear you loud and clear.',
    ],
    neutral: ['Hey, champ.', 'Talk to me.'],
    closers: [
      "What's one move you can make right now?",
      'Want to turn that energy into something useful?',
      'Who or what needs a boundary here?',
    ],
  ),
  'Anxie': _Persona(
    positive: [
      'Oh, that is so good to hear.',
      'That makes my heart settle a little too.',
    ],
    negative: [
      "It's okay, you're safe here.",
      'Oh, I know that feeling.',
      'Gently now.',
    ],
    neutral: ['Hi, it is nice to see you.', 'Hello, take your time.'],
    closers: [
      'Can you be a little kind to yourself today?',
      'What is one thing that feels manageable right now?',
      'Would a slow breath together help?',
    ],
  ),
  'Joy': _Persona(
    positive: ['Yay!', 'Eee, that is amazing!', 'Happy dance!'],
    negative: ['Oh no, come here!', 'Aww, big hug!', 'Hey, sunshine.'],
    neutral: ['Hiii!', 'Hello hello!'],
    closers: [
      "What's something fun we could plan?",
      'Want to hunt for one happy thing today?',
      'What song would match this moment?',
    ],
  ),
  'Dreamer': _Persona(
    positive: ['Mmm, that sounds dreamy.', 'Oh, how lovely.'],
    negative: [
      'Let us float for a moment.',
      'Shh, it is okay.',
      'Mm, soft breaths.',
    ],
    neutral: ['Oh, hello there.', 'Mm, welcome back.'],
    closers: [
      'What would a cosy evening look like for you?',
      'Could you give yourself an early night?',
      'If today were a cloud, what shape would it be?',
    ],
  ),
  'Witty': _Persona(
    positive: ['Look at you, thriving.', 'Well, would you look at that.'],
    negative: [
      'Ah, the plot thickens.',
      'Okay, the universe owes you one.',
      'Rough script today.',
    ],
    neutral: ['Ah, my favourite human.', 'Well, hello.'],
    closers: [
      "What's the funniest tiny detail from today?",
      'If this were a sitcom, what happens in the next scene?',
      'Want me to roast your to-do list?',
    ],
  ),
  'Braveheart': _Persona(
    positive: ['That takes guts, and you did it.', 'Proud of you.'],
    negative: [
      'You are stronger than this moment.',
      'Stand tall, I am right here.',
      'Hey, brave one.',
    ],
    neutral: ['Ready when you are.', 'Hello, warrior.'],
    closers: [
      "What's one brave little step you could take today?",
      'What have you already survived that proves you can handle this?',
      'Who could stand beside you on this?',
    ],
  ),
  'Curio': _Persona(
    positive: ['Ooh, fascinating.', 'How interesting!'],
    negative: [
      'Hmm, that sounds hard.',
      'I wonder what is underneath that.',
      'Interesting, and heavy.',
    ],
    neutral: ['Ooh, hello.', 'Curious to hear more.'],
    closers: [
      'What do you think sparked that feeling?',
      'What did today teach you about yourself?',
      'If you could ask your feelings one question, what would it be?',
    ],
  ),
  'Grumbles': _Persona(
    positive: [
      'Hmph, fine, that is actually good.',
      "Don't tell anyone, but I'm glad.",
    ],
    negative: [
      'Ugh, the worst.',
      'Yeah, that stinks.',
      'Go on, vent. I can take it.',
    ],
    neutral: ['Oh, it is you.', 'Hmph, hello.'],
    closers: [
      'Want to grumble about it some more?',
      'Who do we need to side-eye today?',
      'Snacks first, then problems?',
    ],
  ),
  'Shylo': _Persona(
    positive: ['That is really nice.', 'Mm, I am glad.'],
    negative: [
      "I'm here, quietly.",
      'Mm, that sounds hard.',
      'Take your time.',
    ],
    neutral: ['Hi.', 'Hello, no rush.'],
    closers: [
      'Would some quiet time help?',
      'Want to just sit together for a bit?',
      'Is there a small, calm thing you could do?',
    ],
  ),
};

const _defaultPersona = _Persona(
  positive: ['That is great to hear.'],
  negative: ['I hear you.'],
  neutral: ['Hello.'],
  closers: ['Want to tell me a bit more?'],
);

const _crisisReply =
    "I'm really glad you told me. Please reach out to someone you trust or a "
    'local crisis line right now; you deserve support from a real person.';

const moodLabels = ['Terrible', 'Bad', 'Okay', 'Good', 'Excellent'];
const moodAssets = [
  'assets/terrible.png',
  'assets/bad.png',
  'assets/okay.png',
  'assets/good.png',
  'assets/excellent.png',
];

class _Reading {
  const _Reading(this.feeling, this.topic);
  final _Feeling feeling;
  final String? topic;
}

bool _containsWord(String text, String keyword) {
  if (keyword.contains(' ') || keyword.contains("'")) {
    return text.contains(keyword);
  }
  return RegExp('\\b${RegExp.escape(keyword)}\\b').hasMatch(text);
}

_Reading _read(String message) {
  final text = message.toLowerCase();
  if (_crisisPhrases.any(text.contains)) {
    return const _Reading(_Feeling.crisis, null);
  }

  final scores = <_Feeling, int>{};
  _keywords.forEach((feeling, words) {
    for (final word in words) {
      if (_containsWord(text, word)) {
        scores[feeling] = (scores[feeling] ?? 0) + 1;
      }
    }
  });

  // "not good", "not happy", "don't feel great" flip a positive word.
  final negated = RegExp(
    r"\b(not|never|isn't|wasn't|don't|didn't|no longer)\s+(feeling\s+|feel\s+|so\s+|very\s+|that\s+)?(good|great|happy|okay|ok|fine|better)\b",
  ).hasMatch(text);
  if (negated) {
    scores.remove(_Feeling.happy);
    scores[_Feeling.sad] = (scores[_Feeling.sad] ?? 0) + 2;
  }

  final wordCount = text
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;
  if (scores.containsKey(_Feeling.greeting) &&
      (scores.length > 1 || wordCount > 6)) {
    scores.remove(_Feeling.greeting);
  }

  String? topic;
  for (final entry in _topics.entries) {
    if (entry.value.any((word) => _containsWord(text, word))) {
      topic = entry.key;
      break;
    }
  }

  if (scores.isEmpty) return _Reading(_Feeling.neutral, topic);
  // Ties go to the earlier, more urgent feeling in the enum.
  final best = scores.entries.reduce((a, b) {
    if (b.value > a.value) return b;
    if (b.value == a.value && b.key.index < a.key.index) return b;
    return a;
  });
  return _Reading(best.key, topic);
}

String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

/// What the demo knows about the person chatting, used to make replies
/// refer back to their own check-ins the way the real prompts did.
class DemoAiContext {
  const DemoAiContext({
    required this.firstName,
    this.todayMoodLevel,
    this.topActivity,
  });

  final String firstName;
  final int? todayMoodLevel;
  final String? topActivity;
}

/// The safety reply for a message that mentions self-harm, or null. It runs
/// before any model call, so that answer never depends on the LLM.
String? crisisReplyFor(String message) =>
    _read(message).feeling == _Feeling.crisis ? _crisisReply : null;

/// A companion reply in the API's format: one or two short sentences, under
/// 220 characters, in the companion's voice.
String companionReply({
  required String companionName,
  required String message,
  required List<Json> history,
  required DemoAiContext context,
}) {
  final reading = _read(message);
  if (reading.feeling == _Feeling.crisis) return _crisisReply;

  final persona = _personas[companionName] ?? _defaultPersona;
  final rng = Random(
    Object.hash(message.trim().toLowerCase(), history.length, companionName),
  );
  T pick<T>(List<T> items) => items[rng.nextInt(items.length)];

  final valence = _negative.contains(reading.feeling)
      ? persona.negative
      : _positive.contains(reading.feeling)
      ? persona.positive
      : persona.neutral;

  String core;
  if (reading.feeling == _Feeling.greeting) {
    final level = context.todayMoodLevel;
    core = level != null
        ? 'Hi ${context.firstName}, I saw you checked in feeling '
              '${moodLabels[level - 1].toLowerCase()} today.'
        : "Hi ${context.firstName}, it's good to see you.";
  } else if (reading.topic != null &&
      reading.feeling != _Feeling.thanks &&
      reading.feeling != _Feeling.askCompanion &&
      rng.nextBool()) {
    core = _topicCores[reading.topic]!;
  } else {
    core = pick(_cores[reading.feeling] ?? _cores[_Feeling.neutral]!);
  }

  final opener = pick(valence);
  final closer = pick(persona.closers);
  final shape = rng.nextInt(3);
  String reply;
  if (reading.feeling == _Feeling.greeting ||
      reading.feeling == _Feeling.askCompanion) {
    reply = '$core $closer';
  } else if (shape == 0) {
    reply = '$opener $core';
  } else {
    reply = '$core $closer';
  }

  final lastModel = history.lastWhere(
    (m) => m['role'] == 'model',
    orElse: () => const <String, dynamic>{},
  )['text'];
  if (reply == lastModel) reply = '$opener ${_capitalize(core)}';
  if (reply.length > 220) reply = core;
  return reply;
}

/// Replies for the sample friends, who answer chat messages in the demo.
String friendReply({
  required String friendName,
  required String message,
  required int turn,
}) {
  final text = message.toLowerCase();
  final reading = _read(message);
  final rng = Random(Object.hash(text, turn, friendName));
  T pick<T>(List<T> items) => items[rng.nextInt(items.length)];

  if (reading.feeling == _Feeling.crisis) {
    return "I'm really worried about you. Please talk to someone you trust or a "
        'crisis line right now. I care about you.';
  }
  if (RegExp(
    r'\b(coffee|walk|lunch|dinner|meet|tomorrow|weekend|tonight|plans?)\b',
  ).hasMatch(text)) {
    return pick([
      "Yes! I'm in, just tell me when.",
      'Sounds perfect. Same place as last time?',
      'Count me in!',
    ]);
  }
  switch (reading.feeling) {
    case _Feeling.greeting:
      return pick([
        'Hey you! How is your day going?',
        'Hiii! What is new?',
        'Hey! Was just thinking about you.',
      ]);
    case _Feeling.askCompanion:
      return pick([
        'Pretty good actually! Had a slow morning. You?',
        'Doing okay, a bit tired. How about you?',
      ]);
    case _Feeling.thanks:
      return pick(['Anytime!', 'Of course, that is what friends are for.']);
    case _Feeling.happy:
      return pick([
        'That is amazing, so happy for you!',
        'Love that for you!',
        'Yesss, you deserve it.',
      ]);
    case _Feeling.sad:
    case _Feeling.lonely:
      return pick([
        'I am sorry it is a rough one. Want to talk about it?',
        'Sending you a big hug. I am here.',
        'That sounds hard. Do you want company later?',
      ]);
    case _Feeling.anxious:
    case _Feeling.stressed:
      return pick([
        'That sounds like a lot. One thing at a time, okay?',
        'Ugh, I get that. Want to vent?',
        'You have got this. Take a breather first.',
      ]);
    case _Feeling.angry:
      return pick([
        'Okay that would annoy me too.',
        'Ugh, that is so frustrating. What happened?',
      ]);
    case _Feeling.tired:
      return pick([
        'Get some rest tonight, seriously.',
        'Early night? I am cheering for it.',
      ]);
    case _Feeling.crisis:
    case _Feeling.bored:
    case _Feeling.neutral:
      if (text.trim().endsWith('?')) {
        return pick([
          'Hmm, good question. What do you think?',
          'Honestly? I would go for it.',
          'Let me think and get back to you!',
        ]);
      }
      return pick([
        'Haha fair.',
        'That makes sense.',
        'Tell me more!',
        'Same here honestly.',
        'Oh nice, I did not know that.',
      ]);
  }
}

// ── Mood insights ─────────────────────────────────────────────────────────

class _TaskIdea {
  const _TaskIdea(this.title, this.description, this.points);
  final String title;
  final String description;
  final int points;

  Json toJson() => {
    'title': title,
    'description': description,
    'points': points,
  };
}

const _gentleTasks = [
  _TaskIdea(
    'Text someone you trust',
    'Send a short message to a friend and tell them how you really are.',
    10,
  ),
  _TaskIdea(
    'Step outside for 10 minutes',
    'Get some daylight and fresh air, even just on a doorstep.',
    10,
  ),
  _TaskIdea(
    'Write one kind sentence',
    'Write down one thing you would say to a friend in your shoes.',
    5,
  ),
];
const _calmTasks = [
  _TaskIdea(
    'Try 4-7-8 breathing',
    'Do three slow rounds: in for 4, hold for 7, out for 8.',
    10,
  ),
  _TaskIdea(
    'Brain-dump for 10 minutes',
    'Write every worry down without editing, then close the page.',
    15,
  ),
  _TaskIdea(
    '5-4-3-2-1 grounding',
    'Name five things you see, four you feel and three you hear.',
    10,
  ),
];
const _movementTasks = [
  _TaskIdea(
    'Take a 15-minute walk',
    'Walk somewhere green if you can and leave your phone in your pocket.',
    15,
  ),
  _TaskIdea(
    'Stretch for 10 minutes',
    'Loosen your neck, shoulders and back with slow stretches.',
    10,
  ),
];
const _connectionTasks = [
  _TaskIdea(
    'Plan a short catch-up',
    'Message a friend and pencil in a coffee or a call this week.',
    15,
  ),
];
const _restTasks = [
  _TaskIdea(
    'Screens off before bed',
    'Put devices away 30 minutes before sleep and read instead.',
    15,
  ),
  _TaskIdea(
    'Make a warm drink',
    'Make tea or cocoa and drink it slowly, without multitasking.',
    5,
  ),
];
const _reflectTasks = [
  _TaskIdea(
    'Journal for 10 minutes',
    'Write about one moment from today and how it felt.',
    15,
  ),
  _TaskIdea(
    'Write 3 gratitudes',
    'Note three small wins or moments you appreciated today.',
    15,
  ),
];
const _baseTasks = [
  _TaskIdea(
    'Drink a full glass of water',
    'Refill your glass and finish it before your next task.',
    5,
  ),
  _TaskIdea(
    'Tidy one small space',
    'Spend 10 minutes clearing a desk, shelf or bedside table.',
    10,
  ),
  _TaskIdea(
    'Spend 20 minutes on a hobby',
    'Do something just because you enjoy it.',
    15,
  ),
];

/// Builds `aiMessage` and three `tasks` from the same inputs the Groq prompt
/// used. Choices are seeded by the day, so the card stays stable on refresh.
Json moodInsightsBundle({
  required List<int?> last7,
  required String trendDirection,
  required int trendPercent,
  required List<String> activities,
  required List<Json> boosters,
  required List<String> journalTags,
  required String dateKey,
}) {
  final rng = Random(dateKey.hashCode ^ last7.join().hashCode);
  final logged = last7.whereType<int>().toList();
  final avg = logged.isEmpty
      ? null
      : logged.reduce((a, b) => a + b) / logged.length;
  final lower = activities.map((a) => a.toLowerCase()).toSet();
  final booster = boosters.isNotEmpty
      ? boosters.first['activity'] as String
      : 'a walk';
  final stressSignals =
      lower.intersection({
        'stressed',
        'anxious',
        'busy day',
        'work',
      }).isNotEmpty ||
      journalTags.any((t) => t == 'bad' || t == 'terrible');

  String message;
  if (avg == null) {
    message =
        'Log a few moods this week and I will start spotting patterns for you. '
        'How are you feeling right now?';
  } else if (trendDirection == 'improving') {
    message = trendPercent != 0
        ? 'Your mood is up $trendPercent% on last week, and ${booster.toLowerCase()} days '
              'seem to lift you. What helped most today?'
        : 'Things are trending up this week. Keep leaning on ${booster.toLowerCase()}; '
              'what made today feel lighter?';
  } else if (trendDirection == 'declining') {
    message =
        'This week has felt heavier than last, and that is okay. '
        '${_capitalize(booster.toLowerCase())} has helped before; could you fit a little in today?';
  } else {
    message = avg >= 6
        ? 'Your week looks steady and bright. What is one small thing you want to enjoy today?'
        : 'Your week looks steady. Small, kind routines like ${booster.toLowerCase()} '
              'can nudge it upward. What feels doable today?';
  }
  if (message.length > 220) message = message.substring(0, 217).trimRight();

  final pool = <_TaskIdea>[
    if (avg != null && avg <= 5) ..._gentleTasks,
    if (stressSignals) ..._calmTasks,
    if (lower.contains('exercise') ||
        lower.contains('outdoors') ||
        booster == 'Exercise')
      ..._movementTasks,
    if (lower.contains('bad sleep') || lower.contains('good sleep'))
      ..._restTasks,
    if (lower.contains('social') || lower.contains('family time'))
      ..._connectionTasks,
    ..._reflectTasks,
    ..._baseTasks,
  ];
  final seen = <String>{};
  final unique = pool.where((t) => seen.add(t.title)).toList();
  // Keep the first, most relevant idea and vary the other two day to day.
  final first = unique.first;
  final rest = unique.skip(1).toList()..shuffle(rng);
  final tasks = [first, ...rest.take(2)].map((t) => t.toJson()).toList();

  return {'aiMessage': message, 'tasks': tasks};
}

/// One-line read of a day or week of moods, worded so the backend's
/// link-picking rules (stress, low mood, otherwise calm) still apply.
String detectMood(List<Json> history) {
  final levels = history
      .map((h) => h['moodLevel'])
      .whereType<num>()
      .where((v) => v >= 1 && v <= 5)
      .toList();
  if (levels.isEmpty) {
    return 'Not much logged yet, so a calm, neutral starting point';
  }
  final avg = levels.reduce((a, b) => a + b) / levels.length;
  final activities = history
      .expand(
        (h) => (h['activities'] as List? ?? const []).map(
          (a) => a.toString().toLowerCase(),
        ),
      )
      .toSet();
  final stressed = activities.intersection({
    'stressed',
    'anxious',
    'busy day',
    'argument',
  }).isNotEmpty;
  final low = activities.intersection({'sad', 'bad sleep', 'sick'}).isNotEmpty;

  if (avg >= 4.3) {
    return stressed
        ? 'Upbeat overall, with a little stress at the edges'
        : 'Bright and upbeat';
  }
  if (avg >= 3.5) {
    return stressed
        ? 'Mostly positive, with some stress mixed in'
        : 'Mostly positive and steady';
  }
  if (avg >= 2.7) {
    return stressed
        ? 'Mixed, with ups and downs and some stress'
        : 'Mixed, with ups and downs';
  }
  if (avg >= 1.8) {
    return low ? 'A bit low and drained' : 'Low energy and a little flat';
  }
  return 'Heavy and low, a tough stretch';
}
