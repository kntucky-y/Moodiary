import 'dart:math';

import 'demo_config.dart';
import 'demo_mbti.dart';
import 'demo_store.dart';

/// Points per activity, copied from the calendar screen so seeded logs score
/// the same way the app scores a real check-in.
const Map<String, int> kActivityScores = {
  'Work': -1,
  'Exercise': 2,
  'Yoga': 3,
  'Meditation': 3,
  'Good Sleep': 2,
  'Ate Healthy': 1,
  'Drank Water': 1,
  'Social': 2,
  'Family Time': 2,
  'Date Night': 3,
  'Party': 1,
  'Deep Talk': 2,
  'New Friend': 2,
  'Hobby': 2,
  'Creative': 2,
  'Gaming': 1,
  'Reading': 1,
  'Movies': 1,
  'Music': 1,
  'Cooking': 2,
  'Tidy Up': 1,
  'Finished Task': 2,
  'Planned Day': 1,
  'Studying': 1,
  'Self-care': 2,
  'Rest': 1,
  'Outdoors': 2,
  'Journaling': 2,
  'Bath': 1,
  'Stressed': -2,
  'Anxious': -2,
  'Argument': -3,
  'Bad Sleep': -2,
  'Sick': -2,
  'Busy Day': -1,
  'Sad': -2,
};

const List<int> kMoodLevelPoints = [5, 10, 20, 35, 50];

/// Builds a mood log document with the API's derived scores.
Json buildMoodLog({
  required String id,
  required String userId,
  required String dateKey,
  required int? moodLevel,
  required List<String> activities,
  required int activityScore,
  required int taskScore,
  List<Json> completedTasks = const [],
  required String createdAt,
  String? updatedAt,
}) {
  final moodLevelScore = moodLevel == null
      ? 0
      : kMoodLevelPoints[(moodLevel - 1).clamp(0, 4)];
  final moodScore = moodLevelScore + activityScore;
  return {
    '_id': id,
    'userId': userId,
    'dateKey': dateKey,
    '__v': 0,
    'activities': activities,
    'activityScore': activityScore,
    'createdAt': createdAt,
    'moodLevel': moodLevel,
    'moodLevelScore': moodLevelScore,
    'moodScore': moodScore,
    'score': moodScore + taskScore,
    'taskScore': taskScore,
    'completedTasks': completedTasks,
    'updatedAt': updatedAt ?? createdAt,
  };
}

/// The fictional world a visitor lands in: one demo account with six weeks of
/// history, a few friends who reply, and a small community forum. Ids come
/// from a fixed random seed so a reset keeps the demo account's id, and the
/// visitor's session stays valid.
Json buildDemoSeed() {
  final rng = Random(20261209);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  String id() => newObjectId(at: DateTime(2026, 1, 1), random: rng);
  String at(int daysAgo, {int hour = 20, int minute = 0}) {
    var value = DateTime(
      today.year,
      today.month,
      today.day - daysAgo,
      hour,
      minute,
    );
    // Same-day items written for later in the day would sit in the future.
    if (value.isAfter(now)) value = now.subtract(const Duration(minutes: 20));
    return isoDate(value);
  }

  String keyFor(int daysAgo) =>
      dateKeyOf(DateTime(today.year, today.month, today.day - daysAgo));

  final users = <Json>[];
  Json user({
    required String name,
    required String email,
    required String bio,
    required bool isPublic,
    required int joinedDaysAgo,
    String? mbti,
  }) {
    final doc = <String, dynamic>{
      '_id': id(),
      'name': name,
      'email': email,
      'provider': 'local',
      'avatarUrl': '',
      'bio': bio,
      'isProfilePublic': isPublic,
      'mbtiLatestType': mbti,
      'mbtiLatestScores': null,
      'mbtiLastTestedAt': mbti == null ? null : at(joinedDaysAgo - 1),
      'mbtiAttemptsCount': mbti == null ? 0 : 1,
      'blockedUsers': <String>[],
      'mutedUsers': <String>[],
      'pushTokens': <String>[],
      'createdAt': at(joinedDaysAgo, hour: 9),
      'updatedAt': at(joinedDaysAgo, hour: 9),
      '__v': 0,
    };
    users.add(doc);
    return doc;
  }

  final alex = user(
    name: 'Alex Rivera',
    email: kDemoEmail,
    bio: 'Noticing the good days, one check-in at a time.',
    isPublic: true,
    joinedDaysAgo: 48,
    mbti: 'INFP',
  );
  final mika = user(
    name: 'Mika Santos',
    email: 'mika@example.com',
    bio: 'Plant parent. Sunrise walker. Professional overthinker in recovery.',
    isPublic: true,
    joinedDaysAgo: 120,
    mbti: 'ENFP',
  );
  final jordan = user(
    name: 'Jordan Lee',
    email: 'jordan@example.com',
    bio: 'Coffee, code and very long playlists.',
    isPublic: true,
    joinedDaysAgo: 95,
    mbti: 'INTP',
  );
  final priya = user(
    name: 'Priya Nair',
    email: 'priya@example.com',
    bio: 'Learning to rest without feeling guilty about it.',
    isPublic: true,
    joinedDaysAgo: 80,
    mbti: 'ISFJ',
  );
  final leo = user(
    name: 'Leo Park',
    email: 'leo@example.com',
    bio: 'New here. Trying the whole journaling thing.',
    isPublic: true,
    joinedDaysAgo: 6,
  );
  final sofia = user(
    name: 'Sofia Reyes',
    email: 'sofia@example.com',
    bio: 'Runner, reader, recovering perfectionist.',
    isPublic: true,
    joinedDaysAgo: 40,
    mbti: 'ESTJ',
  );
  final hana = user(
    name: 'Hana Kim',
    email: 'hana@example.com',
    bio: 'Rainy days, warm tea, good books.',
    isPublic: true,
    joinedDaysAgo: 30,
    mbti: 'INFJ',
  );
  final diego = user(
    name: 'Diego Morales',
    email: 'diego@example.com',
    bio: 'Weekend hiker. Weekday spreadsheet wrangler.',
    isPublic: true,
    joinedDaysAgo: 55,
    mbti: 'ESTP',
  );
  final noor = user(
    name: 'Noor Haddad',
    email: 'noor@example.com',
    bio: 'Back from burnout and taking it slow.',
    isPublic: false,
    joinedDaysAgo: 22,
  );
  final ben = user(
    name: 'Ben Carter',
    email: 'ben@example.com',
    bio: '',
    isPublic: false,
    joinedDaysAgo: 14,
  );

  String uid(Json u) => u['_id'] as String;
  String uname(Json u) => u['name'] as String;

  // ── MBTI history for the demo account ──────────────────────────────────
  final mbtiAttempts = <Json>[];
  // Questions 1-23 are forward-scored when odd; 24-30 when even. Disagreeing
  // with forward items and agreeing with reversed ones leans I, N and F; the
  // last block picks J or P.
  List<int> answersFor({required bool judging}) => [
    for (var q = 1; q <= 30; q++)
      if (q <= 23)
        q.isOdd ? 2 : 4
      else if (judging)
        q.isEven ? 4 : 2
      else
        q.isEven ? 2 : 4,
  ];
  for (final (daysAgo, judging) in [(34, true), (12, false)]) {
    final answers = answersFor(judging: judging);
    final result = scoreMbti(answers);
    mbtiAttempts.add({
      '_id': id(),
      'userId': uid(alex),
      'mbtiType': result.type,
      'answers': answers,
      'scores': result.scores,
      'schemaVersion': 1,
      'createdAt': at(daysAgo, hour: 21),
      'updatedAt': at(daysAgo, hour: 21),
      '__v': 0,
    });
  }
  final latestAttempt = mbtiAttempts.last;
  alex
    ..['mbtiLatestType'] = latestAttempt['mbtiType']
    ..['mbtiLatestScores'] = latestAttempt['scores']
    ..['mbtiLastTestedAt'] = latestAttempt['createdAt']
    ..['mbtiAttemptsCount'] = mbtiAttempts.length;

  // ── Mood logs ───────────────────────────────────────────────────────────
  final moods = <Json>[];
  const activityPools = {
    5: [
      'Exercise',
      'Outdoors',
      'Social',
      'Good Sleep',
      'Family Time',
      'Hobby',
      'Music',
      'Cooking',
    ],
    4: [
      'Exercise',
      'Reading',
      'Good Sleep',
      'Finished Task',
      'Journaling',
      'Drank Water',
      'Planned Day',
      'Outdoors',
    ],
    3: [
      'Work',
      'Studying',
      'Rest',
      'Movies',
      'Drank Water',
      'Tidy Up',
      'Reading',
    ],
    2: ['Work', 'Busy Day', 'Stressed', 'Bad Sleep', 'Rest', 'Anxious'],
    1: ['Sad', 'Bad Sleep', 'Argument', 'Stressed'],
  };
  void addMood(
    Json owner,
    int daysAgo,
    int level, {
    List<String>? activities,
    int taskScore = 0,
  }) {
    final pool = activityPools[level]!;
    final picked =
        activities ??
        (List<String>.of(pool)..shuffle(rng)).take(2 + rng.nextInt(2)).toList();
    final activityScore = picked.fold<int>(
      0,
      (sum, name) => sum + (kActivityScores[name] ?? 0),
    );
    moods.add(
      buildMoodLog(
        id: id(),
        userId: uid(owner),
        dateKey: keyFor(daysAgo),
        moodLevel: level,
        activities: picked,
        activityScore: activityScore,
        taskScore: taskScore,
        createdAt: at(daysAgo, hour: 21, minute: rng.nextInt(50)),
      ),
    );
  }

  // The last fortnight is fixed so the home screen always tells a clear story:
  // a rough patch eight to fourteen days ago, then a steady climb.
  const recentLevels = [4, 5, 4, 4, 3, 4, 5, 3, 2, 3, 3, 4, 2, 3];
  for (var i = 0; i < recentLevels.length; i++) {
    final daysAgo = i + 1;
    addMood(
      alex,
      daysAgo,
      recentLevels[i],
      taskScore: daysAgo <= 9 ? [0, 10, 15, 25, 35][rng.nextInt(5)] : 0,
    );
  }
  const skippedDays = {22, 29, 37, 44};
  for (var daysAgo = 15; daysAgo <= 46; daysAgo++) {
    if (skippedDays.contains(daysAgo)) continue;
    final weekday = DateTime(
      today.year,
      today.month,
      today.day - daysAgo,
    ).weekday;
    final weekend = weekday >= DateTime.saturday;
    final roll = rng.nextDouble();
    final level = (weekend ? 3.6 : 3.0) + (roll - 0.5) * 2.4;
    addMood(alex, daysAgo, level.round().clamp(1, 5));
  }

  for (final (owner, levels) in [
    (mika, [5, 4, 4, 5]),
    (jordan, [3, 4, 3]),
    (priya, [2, 3, 3, 4]),
    (sofia, [4, 4]),
    (hana, [3, 4]),
    (diego, [5]),
    (leo, [4]),
    (noor, [3]),
  ]) {
    for (var i = 0; i < levels.length; i++) {
      addMood(owner, i, levels[i]);
    }
  }

  // ── Journal ─────────────────────────────────────────────────────────────
  final journals = <Json>[];
  void addJournal(
    int daysAgo,
    String tag,
    String title,
    String content, {
    bool archived = false,
  }) {
    journals.add({
      '_id': id(),
      'userId': uid(alex),
      'title': title,
      'content': content,
      'tag': tag,
      'isArchived': archived,
      'archivedAt': archived ? at(daysAgo - 1, hour: 10) : null,
      'createdAt': at(daysAgo, hour: 22, minute: 10),
      'updatedAt': at(daysAgo, hour: 22, minute: 10),
      '__v': 0,
    });
  }

  addJournal(
    1,
    'good',
    'Small wins count',
    'Finished the report a day early and actually took a proper lunch break. '
        'Walked the long way home through the park. I keep forgetting how much '
        'twenty minutes outside resets my head.',
  );
  addJournal(
    3,
    'excellent',
    'Sunday reset',
    'Cooked a real dinner, called Mum for an hour and cleaned my desk. '
        'Went to bed without scrolling. Feeling more like myself than I have in weeks.',
  );
  addJournal(
    5,
    'okay',
    'Busy but fine',
    'Back-to-back meetings all afternoon. Not a bad day, just a full one. '
        'Reminder to myself: block out focus time tomorrow.',
  );
  addJournal(
    9,
    'bad',
    "Couldn't switch off",
    'Deadline stress again. Lay awake replaying a conversation from work. '
        'Tried the breathing exercise around 2am and it helped a little.',
  );
  addJournal(
    12,
    'okay',
    'Rainy day thoughts',
    'Stayed in, read half a book, made soup. Quiet, a bit lonely, but '
        'restful. Texted Priya and we are getting coffee next week.',
  );
  addJournal(
    16,
    'good',
    'Morning run',
    'First run in a month. Slow, short and still worth it. Want to make '
        'Tuesday and Friday mornings a thing again.',
  );
  addJournal(
    19,
    'terrible',
    'Draft vent',
    'Just getting this out of my head so I can sleep.',
    archived: true,
  );

  // ── Companion chat ──────────────────────────────────────────────────────
  final chatHistories = <Json>[
    {
      '_id': id(),
      'userId': uid(alex),
      'companionName': 'Dreamer',
      'messages': [
        {
          'role': 'user',
          'text': 'Long week. I think I just need a slow evening.',
        },
        {
          'role': 'model',
          'text':
              'Then let tonight be soft and unhurried, like a cloud drifting '
              'nowhere in particular. What would a cosy evening look like for you?',
        },
        {'role': 'user', 'text': 'Tea, a book and an early night probably.'},
        {
          'role': 'model',
          'text':
              'That sounds like a lovely little nest to land in. Maybe let '
              'the book carry you off somewhere gentle before sleep.',
        },
      ],
      'createdAt': at(2, hour: 21),
      'updatedAt': at(2, hour: 21, minute: 6),
      '__v': 0,
    },
  ];

  // ── Friends ─────────────────────────────────────────────────────────────
  final friendships = <Json>[];
  final friendMessages = <Json>[];
  Json friendship(
    Json other, {
    String role = 'friend',
    required int sinceDaysAgo,
  }) {
    final pair = [uid(alex), uid(other)]..sort();
    final doc = <String, dynamic>{
      '_id': id(),
      'members': [uid(alex), uid(other)],
      'pairKey': pair.join(':'),
      'status': 'active',
      'endedAt': null,
      'lastMessage': null,
      'relationshipRole': role,
      'partnerRequestBy': null,
      'createdAt': at(sinceDaysAgo, hour: 12),
      'updatedAt': at(sinceDaysAgo, hour: 12),
      '__v': 0,
    };
    friendships.add(doc);
    return doc;
  }

  void thread(Json ship, List<(Json, String, int, int, int)> lines) {
    for (final (sender, text, daysAgo, hour, minute) in lines) {
      final createdAt = at(daysAgo, hour: hour, minute: minute);
      friendMessages.add({
        '_id': id(),
        'friendship': ship['_id'],
        'sender': uid(sender),
        'text': text,
        'unsentAt': null,
        'unsentBy': null,
        'deletedFor': <String>[],
        'createdAt': createdAt,
        'updatedAt': createdAt,
        '__v': 0,
      });
      ship['lastMessage'] = {
        'text': text,
        'sender': uid(sender),
        'createdAt': createdAt,
      };
      ship['updatedAt'] = createdAt;
    }
  }

  final withJordan = friendship(jordan, sinceDaysAgo: 30);
  thread(withJordan, [
    (jordan, 'Did you finish that series I recommended?', 6, 19, 2),
    (alex, 'Two episodes left! No spoilers please', 6, 19, 15),
    (jordan, 'My lips are sealed. Mostly.', 6, 19, 16),
    (
      alex,
      'Also thanks for the playlist, it carried me through Monday',
      4,
      9,
      40,
    ),
    (jordan, 'Anytime. Volume 2 drops this weekend', 4, 10, 2),
  ]);

  final withPriya = friendship(priya, sinceDaysAgo: 25);
  thread(withPriya, [
    (alex, 'Coffee next week still on?', 3, 17, 5),
    (priya, 'Yes please! Thursday after work?', 3, 17, 30),
    (alex, 'Perfect. The place with the good cinnamon rolls', 3, 17, 32),
    (priya, 'How are you feeling today? You seemed tired on Monday', 1, 20, 12),
  ]);

  final withMika = friendship(mika, role: 'partner', sinceDaysAgo: 40);
  thread(withMika, [
    (mika, 'Good morning! Sunrise walk was gorgeous today', 2, 7, 5),
    (alex, 'Jealous. I was still asleep', 2, 8, 30),
    (mika, 'Tomorrow then? I will bring coffee', 2, 8, 34),
    (alex, 'Deal. 6:30 at the park gate?', 2, 8, 36),
    (mika, 'See you there', 2, 8, 37),
    (alex, 'That walk was exactly what I needed, thank you', 1, 7, 45),
    (mika, 'Same time next week? Making it a habit', 1, 8, 1),
  ]);

  final friendRequests = <Json>[
    {
      '_id': id(),
      'requester': uid(leo),
      'recipient': uid(alex),
      'status': 'pending',
      'createdAt': at(1, hour: 15),
      'updatedAt': at(1, hour: 15),
      '__v': 0,
    },
    {
      '_id': id(),
      'requester': uid(alex),
      'recipient': uid(sofia),
      'status': 'pending',
      'createdAt': at(2, hour: 11),
      'updatedAt': at(2, hour: 11),
      '__v': 0,
    },
  ];

  // ── Notifications ───────────────────────────────────────────────────────
  final notifications = <Json>[];
  void notify(
    int daysAgo,
    int hour,
    String type,
    Map<String, dynamic> payload, {
    bool read = false,
  }) {
    notifications.add({
      '_id': id(),
      'recipient': uid(alex),
      'type': type,
      'payload': {'type': type, ...payload},
      'isRead': read,
      'readAt': read ? at(daysAgo, hour: hour + 1) : null,
      'createdAt': at(daysAgo, hour: hour),
      'updatedAt': at(daysAgo, hour: hour),
      '__v': 0,
    });
  }

  notify(6, 19, 'friend_message', {
    'friendshipId': withJordan['_id'],
    'text': 'Did you finish that series I recommended?',
    'from': {'id': uid(jordan), 'name': uname(jordan)},
  }, read: true);
  notify(2, 8, 'friend_message', {
    'friendshipId': withMika['_id'],
    'text': 'Tomorrow then? I will bring coffee',
    'from': {'id': uid(mika), 'name': uname(mika)},
  }, read: true);
  notify(1, 15, 'friend_request', {
    'message': '${uname(leo)} sent you a friend request',
    'from': {'id': uid(leo), 'name': uname(leo)},
  });
  notify(1, 20, 'friend_message', {
    'friendshipId': withPriya['_id'],
    'text': 'How are you feeling today? You seemed tired on Monday',
    'from': {'id': uid(priya), 'name': uname(priya)},
  });

  // ── Forums ──────────────────────────────────────────────────────────────
  final posts = <Json>[];
  final everyone = [
    alex,
    mika,
    jordan,
    priya,
    leo,
    sofia,
    hana,
    diego,
    noor,
    ben,
  ];
  void post({
    required Json author,
    required int daysAgo,
    required int hour,
    required String title,
    required String content,
    bool anonymous = false,
    int companionId = 1,
    int likes = 0,
    bool likedByAlex = false,
    bool archived = false,
    List<(Json, String, String, bool)> comments = const [],
  }) {
    final likers = everyone.where((u) => u != author && u != alex).toList()
      ..shuffle(rng);
    final likedBy = [
      ...likers.take(likes).map(uid),
      if (likedByAlex) uid(alex),
    ];
    var minute = 5;
    posts.add({
      '_id': id(),
      'userId': uid(author),
      'authorName': uname(author),
      'authorAvatarUrl': '',
      'companionId': companionId,
      'title': title,
      'content': content,
      'isAnonymous': anonymous,
      'likedBy': likedBy,
      'comments': [
        for (final (commenter, text, asset, commentAnon) in comments)
          {
            '_id': id(),
            'userId': uid(commenter),
            'authorName': uname(commenter),
            'authorAvatarUrl': '',
            'isAnonymous': commentAnon,
            'text': text,
            'moodAsset': asset,
            'createdAt': at(daysAgo, hour: hour + 1, minute: minute += 7),
            'updatedAt': at(daysAgo, hour: hour + 1, minute: minute),
          },
      ],
      'reports': <Json>[],
      'isArchived': archived,
      'archivedAt': archived ? at(daysAgo - 1) : null,
      'createdAt': at(daysAgo, hour: hour),
      'updatedAt': at(daysAgo, hour: hour),
      '__v': 0,
    });
  }

  post(
    author: leo,
    daysAgo: 0,
    hour: 9,
    companionId: 6,
    likes: 3,
    title: 'New here, hi everyone!',
    content:
        'Just started using Moodiary this week. Any tips for actually '
        'sticking with daily check-ins?',
    comments: [
      (
        mika,
        'Welcome! I log right after brushing my teeth at night. Habit stacking works.',
        'assets/good.png',
        false,
      ),
      (
        priya,
        'Do not worry about missing a day. Just pick it back up.',
        'assets/okay.png',
        false,
      ),
    ],
  );
  post(
    author: priya,
    daysAgo: 1,
    hour: 8,
    companionId: 12,
    likes: 6,
    likedByAlex: true,
    title: 'Tiny habit that changed my mornings',
    content:
        'I started leaving my phone in the kitchen overnight. The first '
        'twenty minutes of my day are mine now. Anxiety before work is noticeably lower.',
    comments: [
      (
        jordan,
        'Trying this tonight. My phone is basically glued to my hand.',
        'assets/good.png',
        false,
      ),
      (
        noor,
        'Same here, it helped more than I expected.',
        'assets/excellent.png',
        true,
      ),
    ],
  );
  post(
    author: diego,
    daysAgo: 1,
    hour: 18,
    companionId: 8,
    likes: 4,
    anonymous: true,
    title: 'Anyone else exhausted after socialising?',
    content:
        'I love my friends, but after a big weekend I need two quiet days '
        'to recover. Is that normal or am I just antisocial?',
    comments: [
      (
        hana,
        'Totally normal. Some of us recharge alone and that is okay.',
        'assets/okay.png',
        false,
      ),
      (
        alex,
        'Same! I block out a quiet evening after every big plan now.',
        'assets/good.png',
        false,
      ),
      (
        sofia,
        'Scheduling recovery time helped me a lot.',
        'assets/good.png',
        true,
      ),
    ],
  );
  post(
    author: alex,
    daysAgo: 2,
    hour: 21,
    companionId: 7,
    likes: 5,
    title: 'What helps you wind down at night?',
    content:
        'My brain loves to replay the whole day at 11pm. Looking for things '
        'that actually help you switch off. Mine so far: tea and a paper book.',
    comments: [
      (
        mika,
        'A short walk after dinner and no screens in bed.',
        'assets/love.png',
        false,
      ),
      (
        priya,
        'Writing tomorrow\'s to-do list so it is out of my head.',
        'assets/good.png',
        false,
      ),
      (jordan, 'Lo-fi playlist and a podcast timer.', 'assets/okay.png', false),
    ],
  );
  post(
    author: mika,
    daysAgo: 3,
    hour: 7,
    companionId: 6,
    likes: 8,
    likedByAlex: true,
    title: 'Gratitude thread: one good thing today',
    content:
        'I will start: the sunrise was pink and orange this morning and I '
        'actually saw it. Your turn.',
    comments: [
      (
        alex,
        'A friend checked in on me without me asking.',
        'assets/love.png',
        false,
      ),
      (
        hana,
        'Fresh bread from the bakery on my street.',
        'assets/excellent.png',
        false,
      ),
      (
        diego,
        'Finished a hike I had been putting off for months.',
        'assets/excellent.png',
        false,
      ),
      (leo, 'Found this community.', 'assets/good.png', false),
    ],
  );
  post(
    author: noor,
    daysAgo: 4,
    hour: 12,
    companionId: 3,
    likes: 7,
    anonymous: true,
    title: 'First week back after burnout',
    content:
        'Went back to work part-time this week. Some days were fine, some '
        'were hard. Trying to be patient with myself.',
    comments: [
      (
        priya,
        'Part-time is such a smart way to ease in. Proud of you.',
        'assets/love.png',
        false,
      ),
      (
        sofia,
        'Patience is the hardest part. You are doing it.',
        'assets/good.png',
        false,
      ),
    ],
  );
  post(
    author: jordan,
    daysAgo: 5,
    hour: 9,
    companionId: 8,
    likes: 3,
    title: 'Playlist that gets me through Mondays',
    content:
        'Upbeat but not chaotic, mostly instrumental. Happy to share the '
        'link if anyone wants it. What do you listen to when you need a lift?',
    comments: [
      (diego, 'Old film soundtracks for me.', 'assets/good.png', false),
    ],
  );
  post(
    author: ben,
    daysAgo: 6,
    hour: 23,
    companionId: 2,
    likes: 9,
    anonymous: true,
    title: 'Struggling to ask for help',
    content:
        'I always tell people I am fine. I am not sure how to start being '
        'honest without feeling like a burden.',
    comments: [
      (
        mika,
        'You are not a burden. Maybe start with one person and one sentence.',
        'assets/love.png',
        false,
      ),
      (
        hana,
        'Writing it down first helped me find the words.',
        'assets/okay.png',
        false,
      ),
      (alex, 'Rooting for you. Small steps count.', 'assets/good.png', false),
    ],
  );
  post(
    author: hana,
    daysAgo: 8,
    hour: 16,
    companionId: 7,
    likes: 4,
    title: 'Rainy day self-care ideas',
    content:
        'Mine: a long bath, a comfort film and soup. Add yours so we have a '
        'list for the next grey day.',
    comments: [
      (
        priya,
        'Baking something simple. The smell alone helps.',
        'assets/good.png',
        false,
      ),
    ],
  );
  post(
    author: alex,
    daysAgo: 18,
    hour: 22,
    companionId: 7,
    archived: true,
    title: 'Exam week stress',
    content: 'Old post from a rough week. Keeping it archived for now.',
  );

  return {
    'version': 1,
    'anchorDateKey': dateKeyOf(today),
    Col.users: users,
    Col.moods: moods,
    Col.journals: journals,
    Col.posts: posts,
    Col.friendRequests: friendRequests,
    Col.friendships: friendships,
    Col.friendMessages: friendMessages,
    Col.chatStates: <Json>[],
    Col.notifications: notifications,
    Col.mbtiAttempts: mbtiAttempts,
    Col.chatHistories: chatHistories,
    Col.moodInsights: <Json>[],
    Col.userReports: <Json>[],
  };
}
