const express = require('express');
const router = express.Router();
const bcrypt = require('bcryptjs');
const mongoose = require('mongoose');

const User = require('../models/User');
const MoodLog = require('../models/Mood');
const ForumPost = require('../models/ForumPost');
const UserReport = require('../models/UserReport');
const MbtiTestAttempt = require('../models/MbtiTestAttempt');
const Friendship = require('../models/Friendship');
const FriendRequest = require('../models/FriendRequest');
const FriendChatState = require('../models/FriendChatState');
const FriendMessage = require('../models/FriendMessage');
const JournalEntry = require('../models/JournalEntry');
const NotificationHistory = require('../models/NotificationHistory');
const ChatHistory = require('../models/ChatHistory');
const MoodInsight = require('../models/MoodInsight');
const auth = require('../middleware/auth');
const { createRateLimiter } = require('../middleware/rate_limit');
const { scoreMbti } = require('../utils/mbti');
const { disconnectUser, getIO, emitNotification } = require('../socket');
const { endSessions, resolveUserId, signToken } = require('../utils/session');
const { escapeHtml, normalizeEmail, sendWeeklyReportEmail } = require('../utils/email');
const { verifyGoogleToken } = require('../utils/google');
const { describeError } = require('../utils/errors');

const GOOGLE_CONFIRM_MS = 5 * 60 * 1000;

const sanitizeUser = (user) => ({
  id: user._id,
  name: user.name,
  email: user.email,
  avatarUrl: user.avatarUrl,
  bio: user.bio,
  provider: user.provider,
  isProfilePublic: Boolean(user.isProfilePublic),
  createdAt: user.createdAt,
  mbtiLatestType: user.mbtiLatestType || null,
  mbtiLastTestedAt: user.mbtiLastTestedAt || null,
  mbtiAttemptsCount: user.mbtiAttemptsCount || 0,
});

const MOOD_LABELS = ['Terrible', 'Bad', 'Okay', 'Good', 'Excellent'];
const MOOD_ASSETS = [
  'assets/terrible.png',
  'assets/bad.png',
  'assets/okay.png',
  'assets/good.png',
  'assets/excellent.png',
];

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

const parseDateKey = (dateKey) => {
  if (typeof dateKey !== 'string') return null;
  const parts = dateKey.split('-');
  if (parts.length !== 3) return null;
  const y = Number(parts[0]);
  const m = Number(parts[1]);
  const d = Number(parts[2]);
  if (!Number.isInteger(y) || !Number.isInteger(m) || !Number.isInteger(d)) {
    return null;
  }
  return new Date(y, m - 1, d);
};

const toDateKey = (date) => {
  const y = date.getFullYear().toString().padStart(4, '0');
  const m = (date.getMonth() + 1).toString().padStart(2, '0');
  const d = date.getDate().toString().padStart(2, '0');
  return `${y}-${m}-${d}`;
};

const hasProgress = (entry) => {
  if (!entry || typeof entry !== 'object') return false;
  if (typeof entry.moodLevel === 'number' && entry.moodLevel >= 1 && entry.moodLevel <= 5) {
    return true;
  }
  if (typeof entry.taskScore === 'number' && entry.taskScore > 0) {
    return true;
  }
  if (typeof entry.activityScore === 'number' && entry.activityScore > 0) {
    return true;
  }
  if (typeof entry.score === 'number' && entry.score > 0) {
    return true;
  }
  if (Array.isArray(entry.activities) && entry.activities.length > 0) {
    return true;
  }
  return false;
};

const calculateCurrentStreak = (moodLogs) => {
  const dateKeys = new Set();
  for (const entry of moodLogs || []) {
    if (!hasProgress(entry)) continue;
    const dateKey = entry.dateKey;
    if (typeof dateKey === 'string' && dateKey.length > 0) {
      dateKeys.add(dateKey);
    }
  }

  if (dateKeys.size === 0) return 0;

  const sorted = Array.from(dateKeys).sort((a, b) => b.localeCompare(a));
  const latestDate = parseDateKey(sorted[0]);
  if (!latestDate) return 0;

  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const latest = new Date(latestDate.getFullYear(), latestDate.getMonth(), latestDate.getDate());
  const msPerDay = 24 * 60 * 60 * 1000;
  const gapFromToday = Math.floor((today.getTime() - latest.getTime()) / msPerDay);
  if (gapFromToday > 1) return 0;

  let streak = 1;
  let cursor = latest;
  while (true) {
    const prev = new Date(cursor);
    prev.setDate(prev.getDate() - 1);
    const prevKey = toDateKey(prev);
    if (dateKeys.has(prevKey)) {
      streak += 1;
      cursor = prev;
    } else {
      break;
    }
  }
  return streak;
};

const ensureOwnUser = (req, res) => {
  if (req.userId !== req.params.id) {
    res.status(403).json({ error: 'Unauthorized' });
    return false;
  }
  return true;
};

const mbtiSubmitLimiter = createRateLimiter({
  windowMs: 60 * 60 * 1000,
  max: 3,
  message: 'Too many MBTI submissions. Please try again in an hour.',
  keyGenerator: (req) => `mbti:${req.userId || req.ip}`,
});

const profileUpdateLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 10,
  message: 'Too many profile updates. Please wait a moment and try again.',
  keyGenerator: (req) => `profile:${req.userId || req.ip}`,
});

const profileVisibilityLimiter = createRateLimiter({
  windowMs: 5 * 60 * 1000,
  max: 30,
  message: 'Too many visibility updates. Please wait a moment and try again.',
  keyGenerator: (req) => `profile-visibility:${req.userId || req.ip}`,
});

const userActionLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 20,
  message: 'Too many account actions. Please slow down and try again.',
  keyGenerator: (req) => `user-action:${req.userId || req.ip}`,
});

const reportLimiter = createRateLimiter({
  windowMs: 60 * 60 * 1000,
  max: 5,
  message: 'Too many reports. Please try again later.',
  keyGenerator: (req) => `report:${req.userId || req.ip}`,
});

function serializePublicPost(post) {
  return {
    id: String(post._id),
    title: post.title,
    content: post.content,
    isAnonymous: post.isAnonymous,
    createdAt: post.createdAt,
    companionId: post.companionId || 1,
  };
}

function serializePartner(friendship, userId) {
  if (!friendship) return null;
  const partner = (friendship.members || []).find(
    (member) => member && member._id.toString() !== userId.toString(),
  );
  if (!partner?._id) return null;
  return {
    id: partner._id.toString(),
    name: partner.name || 'Partner',
    avatarUrl: partner.avatarUrl || '',
  };
}

async function getOptionalRequesterId(req) {
  const header = req.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) return null;
  return resolveUserId(header.slice(7));
}

// GET /api/users/profile/:id - Get user profile
router.get('/profile/:id', async (req, res) => {
  try {
    const { id } = req.params;
    if (!mongoose.Types.ObjectId.isValid(id)) {
      return res.status(400).json({ error: 'Invalid user ID' });
    }

    const requesterId = await getOptionalRequesterId(req);
    const [user, latestMood, publicPosts, moodLogs, partnerFriendship] = await Promise.all([
      User.findById(id).select(
        'name email avatarUrl bio isProfilePublic createdAt mbtiLatestType mbtiLastTestedAt mbtiAttemptsCount',
      ).lean(),
      MoodLog.findOne({ userId: id, moodLevel: { $ne: null } })
        .select('moodLevel dateKey')
        .sort({ dateKey: -1, createdAt: -1 })
        .lean(),
      ForumPost.find({
        userId: id,
        isArchived: { $ne: true },
        isAnonymous: { $ne: true },
      })
        .select('_id title content isAnonymous createdAt companionId')
        .sort({ createdAt: -1 })
        .limit(6)
        .lean(),
      MoodLog.find({ userId: id })
        .select('dateKey moodLevel taskScore activityScore score activities')
        .sort({ dateKey: -1, createdAt: -1 })
        .limit(60)
        .lean(),
      Friendship.findOne({
        members: id,
        relationshipRole: 'partner',
        $or: [{ status: 'active' }, { status: { $exists: false } }],
      })
        .populate('members', 'name avatarUrl')
        .lean(),
    ]);

    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    const isOwner = requesterId === id;
    if (!user.isProfilePublic && !isOwner) {
      // Private profiles are only visible to the owner.
      return res.status(403).json({ error: 'This profile is private.' });
    }

    const currentMood = latestMood
      ? {
          level: latestMood.moodLevel,
          label: MOOD_LABELS[(latestMood.moodLevel || 3) - 1] || 'Okay',
          asset:
            MOOD_ASSETS[(latestMood.moodLevel || 3) - 1] || 'assets/okay.png',
          dateKey: latestMood.dateKey,
        }
      : null;

    const currentStreak = calculateCurrentStreak(moodLogs);

    res.json({
      user: {
        ...sanitizeUser(user),
        email: isOwner ? user.email : undefined,
      },
      currentMood,
      currentStreak,
      partner: serializePartner(partnerFriendship, id),
      publicPosts: publicPosts.map(serializePublicPost),
    });
  } catch (err) {
    console.error('Get user error', describeError(err));
    res.status(500).json({ error: 'Unable to fetch user profile' });
  }
});

// GET /api/users/search?query=... - Search users
router.get('/search/query', auth, async (req, res) => {
  try {
    const query = (req.query.query || '').toString().trim();
    const limit = Math.min(30, Math.max(1, Number(req.query.limit) || 20));
    const offset = Math.max(0, Number(req.query.offset) || 0);
    const excludeBlocked = String(req.query.excludeBlocked ?? 'true').toLowerCase() !== 'false';

    if (query.length < 2) {
      return res.status(400).json({ error: 'Query must be at least 2 characters' });
    }

    const regex = new RegExp(escapeRegex(query), 'i');
    const currentUser = await User.findById(req.userId, 'blockedUsers mutedUsers').lean();
    const blockedSet = new Set((currentUser?.blockedUsers || []).map((id) => id.toString()));
    const mutedSet = new Set((currentUser?.mutedUsers || []).map((id) => id.toString()));

    const baseFilter = {
      $or: [
        { name: regex },
        // The whole address only, so a search cannot reveal part of one.
        { email: query.toLowerCase() },
      ],
      _id: { $ne: req.userId },
    };

    const [matches, total] = await Promise.all([
      User.find(baseFilter)
        .select('name avatarUrl bio createdAt')
        .sort({ createdAt: -1 })
        .skip(offset)
        .limit(limit)
        .lean(),
      User.countDocuments(baseFilter),
    ]);

    const results = matches
      .filter((user) => {
        if (!excludeBlocked) return true;
        const userId = user._id.toString();
        return !blockedSet.has(userId) && !mutedSet.has(userId);
      })
      .map((user) => ({
        id: user._id.toString(),
        name: user.name,
        avatarUrl: user.avatarUrl,
        bio: user.bio,
      }));

    res.json({
      results,
      total,
      offset,
      limit,
      hasMore: offset + results.length < total,
    });
  } catch (err) {
    console.error('Search users error', describeError(err));
    res.status(500).json({ error: 'Unable to search users' });
  }
});

// GET /api/users/search/suggested - Suggested user accounts
router.get('/search/suggested', auth, async (req, res) => {
  try {
    const limit = Math.min(20, Math.max(1, Number(req.query.limit) || 10));
    const selfUserId = req.userId.toString();
    const [currentUser, friendships, pendingRequests] = await Promise.all([
      User.findById(req.userId, 'blockedUsers mutedUsers').lean(),
      Friendship.find({
        members: req.userId,
        $or: [{ status: 'active' }, { status: { $exists: false } }],
      })
        .select('members')
        .lean(),
      FriendRequest.find({
        status: 'pending',
        $or: [{ requester: req.userId }, { recipient: req.userId }],
      })
        .select('requester recipient')
        .lean(),
    ]);

    const blockedSet = new Set((currentUser?.blockedUsers || []).map((id) => id.toString()));
    const mutedSet = new Set((currentUser?.mutedUsers || []).map((id) => id.toString()));
    const connectedSet = new Set();

    for (const friendship of friendships) {
      for (const memberId of friendship.members || []) {
        const member = memberId?.toString();
        if (member && member !== selfUserId) {
          connectedSet.add(member);
        }
      }
    }

    for (const request of pendingRequests) {
      const requester = request.requester?.toString();
      const recipient = request.recipient?.toString();
      const otherUserId = requester === selfUserId ? recipient : requester;
      if (otherUserId) {
        connectedSet.add(otherUserId);
      }
    }

    const excludedIds = [
      req.userId,
      ...Array.from(connectedSet),
    ];

    const candidates = await User.find({ _id: { $nin: excludedIds } })
      .select('name avatarUrl bio createdAt')
      .sort({ createdAt: -1 })
      .limit(limit * 3)
      .lean();

    const results = candidates
      .filter((user) => {
        const userId = user._id.toString();
        return (
          !blockedSet.has(userId) &&
          !mutedSet.has(userId) &&
          !connectedSet.has(userId)
        );
      })
      .slice(0, limit)
      .map((user) => ({
        id: user._id.toString(),
        name: user.name,
        avatarUrl: user.avatarUrl,
        bio: user.bio,
      }));

    res.json({ results });
  } catch (err) {
    console.error('Suggested users error', describeError(err));
    res.status(500).json({ error: 'Unable to load suggested users' });
  }
});

// POST /api/users/:id/report - Report a user for moderation review
router.post('/:id/report', auth, reportLimiter, async (req, res) => {
  try {
    const { reason, details } = req.body;
    const targetUserId = req.params.id;

    if (!mongoose.Types.ObjectId.isValid(targetUserId)) {
      return res.status(400).json({ error: 'Invalid user ID' });
    }

    if (!reason || typeof reason !== 'string' || !reason.trim()) {
      return res.status(400).json({ error: 'Reason is required' });
    }

    if (req.userId === targetUserId) {
      return res.status(400).json({ error: 'Cannot report yourself' });
    }

    const targetUser = await User.findById(targetUserId).select('_id');
    if (!targetUser) {
      return res.status(404).json({ error: 'User not found' });
    }

    await UserReport.create({
      reporterId: req.userId,
      targetUserId,
      reason: reason.trim().substring(0, 100),
      details: typeof details === 'string' ? details.trim().substring(0, 1000) : '',
    });

    res.json({ message: 'Report submitted successfully' });
  } catch (err) {
    console.error('Report user error', describeError(err));
    res.status(500).json({ error: 'Unable to submit report' });
  }
});

// POST /api/users/:id/mbti/submit - Submit MBTI answers and compute result
router.post('/:id/mbti/submit', auth, mbtiSubmitLimiter, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const { answers } = req.body;
    const result = scoreMbti(answers);
    if (result.error) {
      return res.status(400).json({ error: result.error });
    }

    const user = await User.findById(req.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    await MbtiTestAttempt.create({
      userId: req.userId,
      mbtiType: result.type,
      answers,
      scores: result.scores,
    });

    user.mbtiLatestType = result.type;
    user.mbtiLatestScores = result.scores;
    user.mbtiLastTestedAt = new Date();
    user.mbtiAttemptsCount = (user.mbtiAttemptsCount || 0) + 1;
    await user.save();

    res.json({
      result: {
        type: result.type,
        scores: result.scores,
        suggestedCompanionIds: result.suggestedCompanionIds,
        suggestedCompanions: result.suggestedCompanions,
      },
      attemptsCount: user.mbtiAttemptsCount,
      testedAt: user.mbtiLastTestedAt,
    });
  } catch (err) {
    console.error('Submit MBTI error', describeError(err));
    res.status(500).json({ error: 'Unable to submit MBTI test' });
  }
});

// GET /api/users/:id/mbti/history - Get MBTI test history
router.get('/:id/mbti/history', auth, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const limit = Math.min(50, Math.max(1, Number(req.query.limit) || 10));
    const offset = Math.max(0, Number(req.query.offset) || 0);

    const [items, total] = await Promise.all([
      MbtiTestAttempt.find({ userId: req.userId })
        .sort({ createdAt: -1 })
        .skip(offset)
        .limit(limit)
        .select('mbtiType scores createdAt')
        .lean(),
      MbtiTestAttempt.countDocuments({ userId: req.userId }),
    ]);

    res.json({
      items: items.map((entry) => ({
        id: entry._id.toString(),
        mbtiType: entry.mbtiType,
        scores: entry.scores,
        createdAt: entry.createdAt,
      })),
      total,
      limit,
      offset,
      hasMore: offset + items.length < total,
    });
  } catch (err) {
    console.error('MBTI history error', describeError(err));
    res.status(500).json({ error: 'Unable to fetch MBTI history' });
  }
});

// PATCH /api/users/:id - Update user profile (authenticated)
router.patch('/:id', auth, async (req, res) => {
  try {
    // Only allow users to update their own profile
    if (req.userId !== req.params.id) {
      return res.status(403).json({ error: 'Unauthorized' });
    }

    const {
      name,
      bio,
      avatarUrl,
      currentPassword,
      newPassword,
      mbtiLatestType,
      isProfilePublic,
    } = req.body;

    const email = normalizeEmail(req.body.email);
    if (req.body.email && !email) {
      return res.status(400).json({ error: 'Enter a valid email address' });
    }

    const updatesOnlyVisibility = req.body && Object.keys(req.body).length === 1 &&
      Object.prototype.hasOwnProperty.call(req.body, 'isProfilePublic');
    const limiter = updatesOnlyVisibility
      ? profileVisibilityLimiter
      : profileUpdateLimiter;
    let limiterPassed = false;
    await new Promise((resolve) => {
      limiter(req, res, () => {
        limiterPassed = true;
        resolve();
      });
    });
    if (!limiterPassed) return;

    const user = await User.findById(req.params.id);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    // The new address would be unconfirmed, and the app has no code step for it.
    if (email && email !== user.email) {
      return res
        .status(400)
        .json({ error: 'Changing your email is not available yet' });
    }

    // Update name
    if (name && typeof name === 'string' && name.trim().length > 0) {
      user.name = name.trim();
    }

    // Update bio
    if (bio !== undefined) {
      user.bio = typeof bio === 'string' ? bio.trim().substring(0, 500) : '';
    }

    if (isProfilePublic !== undefined) {
      if (typeof isProfilePublic !== 'boolean') {
        return res.status(400).json({ error: 'isProfilePublic must be a boolean' });
      }
      user.isProfilePublic = isProfilePublic;
    }

    // Update avatar
    if (avatarUrl && typeof avatarUrl === 'string') {
      user.avatarUrl = avatarUrl.trim();
    }

    // Optional manual MBTI type override from trusted client flows.
    if (mbtiLatestType !== undefined && mbtiLatestType !== null) {
      const allowedTypes = new Set([
        'ISTJ', 'ISFJ', 'INFJ', 'INTJ',
        'ISTP', 'ISFP', 'INFP', 'INTP',
        'ESTP', 'ESFP', 'ENFP', 'ENTP',
        'ESTJ', 'ESFJ', 'ENFJ', 'ENTJ',
      ]);
      if (!allowedTypes.has(mbtiLatestType)) {
        return res.status(400).json({ error: 'Invalid MBTI type' });
      }
      user.mbtiLatestType = mbtiLatestType;
      user.mbtiLastTestedAt = new Date();
    }

    // Change password if requested
    if (newPassword) {
      if (!user.password) {
        return res.status(400).json({
          error: 'This account uses Google. Log out and use Forgot password to set a password.',
        });
      }

      if (!currentPassword) {
        return res
          .status(400)
          .json({ error: 'Current password required to change password' });
      }

      const match = await bcrypt.compare(currentPassword, user.password);
      if (!match) {
        return res.status(401).json({ error: 'Incorrect current password' });
      }

      if (typeof newPassword !== 'string' || newPassword.trim().length < 8) {
        return res
          .status(400)
          .json({ error: 'Password must be at least 8 characters long' });
      }

      user.password = await bcrypt.hash(newPassword, 12);
      endSessions(user);
    }

    await user.save();
    if (!newPassword) {
      return res.json({ user: sanitizeUser(user) });
    }

    // The new token keeps the device that made the change signed in.
    disconnectUser(user._id);
    res.json({ user: sanitizeUser(user), token: signToken(user) });
  } catch (err) {
    console.error('Update profile error', describeError(err));
    res.status(500).json({ error: 'Unable to update profile' });
  }
});

// DELETE /api/users/:id - Delete account (authenticated)
router.delete('/:id', auth, profileUpdateLimiter, async (req, res) => {
  try {
    // Only allow users to delete their own account
    if (req.userId !== req.params.id) {
      return res.status(403).json({ error: 'Unauthorized' });
    }

    const { password, googleToken } = req.body;
    if (!password && !googleToken) {
      return res
        .status(400)
        .json({ error: 'Password required to delete account' });
    }

    const user = await User.findById(req.params.id);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    if (googleToken) {
      // Only a sign-in from the last few minutes counts as confirming.
      const google = await verifyGoogleToken(googleToken);
      if (!google || google.id !== user.providerId ||
          Date.now() - google.issuedAt > GOOGLE_CONFIRM_MS) {
        return res.status(401).json({
          error: 'Confirm with the Google account you use for Moodiary',
        });
      }
    } else if (!user.password) {
      return res
        .status(400)
        .json({ error: 'This account uses Google. Confirm with Google instead.' });
    } else if (!(await bcrypt.compare(password, user.password))) {
      return res.status(401).json({ error: 'Incorrect password' });
    }

    const friendshipIds = await Friendship.find({
      members: req.userId,
    }).distinct('_id');

    await Promise.all([
      MoodLog.deleteMany({ userId: req.userId }),
      MoodInsight.deleteMany({ userId: req.userId }),
      ChatHistory.deleteMany({ userId: req.userId }),
      ForumPost.deleteMany({ userId: req.userId }),
      ForumPost.updateMany(
        {
          $or: [
            { 'comments.userId': req.userId },
            { likedBy: req.userId },
            { 'reports.reporterId': req.userId },
          ],
        },
        {
          $pull: {
            comments: { userId: req.userId },
            likedBy: req.userId,
            reports: { reporterId: req.userId },
          },
        },
        { timestamps: false },
      ),
      // Reports about this user stay, so leaving can't erase them.
      UserReport.deleteMany({ reporterId: req.userId }),
      MbtiTestAttempt.deleteMany({ userId: req.userId }),
      JournalEntry.deleteMany({ userId: req.userId }),
      // Friends' notifications hold the text of messages this user sent.
      NotificationHistory.deleteMany({
        $or: [{ recipient: req.userId }, { 'payload.from.id': req.userId }],
      }),
      Friendship.deleteMany({ members: req.userId }),
      FriendRequest.deleteMany({
        $or: [{ requester: req.userId }, { recipient: req.userId }],
      }),
      FriendMessage.deleteMany({ friendship: { $in: friendshipIds } }),
      FriendChatState.deleteMany({ friendship: { $in: friendshipIds } }),
      User.updateMany({}, {
        $pull: {
          blockedUsers: req.userId,
          mutedUsers: req.userId,
        },
      }),
    ]);

    await User.findByIdAndDelete(req.params.id);

    res.json({ message: 'Account deleted successfully' });
  } catch (err) {
    console.error('Delete account error', describeError(err));
    res.status(500).json({ error: 'Unable to delete account' });
  }
});

// POST /api/users/:id/block - Block user
router.post('/:id/block', auth, userActionLimiter, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const { targetUserId } = req.body;

    if (!targetUserId) {
      return res.status(400).json({ error: 'Target user ID is required' });
    }

    if (req.userId === targetUserId) {
      return res.status(400).json({ error: 'Cannot block yourself' });
    }

    // Validate ObjectId
    if (!mongoose.Types.ObjectId.isValid(targetUserId)) {
      return res.status(400).json({ error: 'Invalid user ID' });
    }

    const user = await User.findById(req.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    // Check if already blocked
    if (user.blockedUsers.some((id) => id.toString() === targetUserId)) {
      return res.status(400).json({ error: 'User already blocked' });
    }

    user.blockedUsers.push(targetUserId);

    const friendship = await Friendship.findOne({
      members: { $all: [req.userId, targetUserId] },
      $or: [{ status: 'active' }, { status: { $exists: false } }],
    });
    if (friendship) {
      friendship.status = 'archived';
      friendship.endedAt = new Date();
      await friendship.save();

      try {
        getIO().to(`friendship:${friendship._id}`).emit('friends:removed', {
          friendshipId: friendship._id.toString(),
        });
      } catch (_) {
        // Socket layer not initialized; skip emit.
      }

      emitNotification([req.userId, targetUserId], {
        type: 'friend_removed',
        friendshipId: friendship._id.toString(),
        targetUserId,
        message: 'Friendship ended',
        at: new Date().toISOString(),
      });
    }

    await FriendRequest.deleteMany({
      $or: [
        { requester: req.userId, recipient: targetUserId },
        { requester: targetUserId, recipient: req.userId },
      ],
      status: 'pending',
    });

    await user.save();

    res.json({ message: 'User blocked successfully' });
  } catch (err) {
    console.error('Block user error', describeError(err));
    res.status(500).json({ error: 'Unable to block user' });
  }
});

// POST /api/users/:id/unblock - Unblock user
router.post('/:id/unblock', auth, userActionLimiter, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const { targetUserId } = req.body;

    if (!targetUserId) {
      return res.status(400).json({ error: 'Target user ID is required' });
    }

    const user = await User.findById(req.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    user.blockedUsers = user.blockedUsers.filter(
      (id) => id.toString() !== targetUserId
    );
    await user.save();

    res.json({ message: 'User unblocked successfully' });
  } catch (err) {
    console.error('Unblock user error', describeError(err));
    res.status(500).json({ error: 'Unable to unblock user' });
  }
});

// GET /api/users/:id/blocked - Get list of blocked users
router.get('/:id/blocked', auth, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const user = await User.findById(req.params.id)
      .populate('blockedUsers', 'name avatarUrl')
      .select('blockedUsers');

    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    res.json({ blockedUsers: user.blockedUsers });
  } catch (err) {
    console.error('Get blocked users error', describeError(err));
    res.status(500).json({ error: 'Unable to fetch blocked users' });
  }
});

// POST /api/users/:id/mute - Mute user (chat + notifications)
router.post('/:id/mute', auth, userActionLimiter, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const { targetUserId } = req.body;

    if (!targetUserId) {
      return res.status(400).json({ error: 'Target user ID is required' });
    }

    if (req.userId === targetUserId) {
      return res.status(400).json({ error: 'Cannot mute yourself' });
    }

    if (!mongoose.Types.ObjectId.isValid(targetUserId)) {
      return res.status(400).json({ error: 'Invalid user ID' });
    }

    const activeFriendship = await Friendship.findOne({
      members: { $all: [req.userId, targetUserId] },
      $or: [{ status: 'active' }, { status: { $exists: false } }],
    }).select('_id');

    if (!activeFriendship) {
      return res
        .status(400)
        .json({ error: 'You can only mute users you are friends with' });
    }

    const user = await User.findById(req.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    if (user.mutedUsers.some((id) => id.toString() === targetUserId)) {
      return res.status(400).json({ error: 'User already muted' });
    }

    user.mutedUsers.push(targetUserId);
    await user.save();

    res.json({ message: 'User muted successfully' });
  } catch (err) {
    console.error('Mute user error', describeError(err));
    res.status(500).json({ error: 'Unable to mute user' });
  }
});

// POST /api/users/:id/unmute - Unmute user
router.post('/:id/unmute', auth, userActionLimiter, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const { targetUserId } = req.body;

    if (!targetUserId) {
      return res.status(400).json({ error: 'Target user ID is required' });
    }

    const user = await User.findById(req.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    user.mutedUsers = user.mutedUsers.filter(
      (id) => id.toString() !== targetUserId,
    );
    await user.save();

    res.json({ message: 'User unmuted successfully' });
  } catch (err) {
    console.error('Unmute user error', describeError(err));
    res.status(500).json({ error: 'Unable to unmute user' });
  }
});

// GET /api/users/:id/muted - Get list of muted users
router.get('/:id/muted', auth, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const user = await User.findById(req.params.id)
      .populate('mutedUsers', 'name avatarUrl')
      .select('mutedUsers');

    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    res.json({ mutedUsers: user.mutedUsers });
  } catch (err) {
    console.error('Get muted users error', describeError(err));
    res.status(500).json({ error: 'Unable to fetch muted users' });
  }
});

// POST /api/users/:id/weekly-report - Send weekly report email to owner
router.post('/:id/weekly-report', auth, userActionLimiter, async (req, res) => {
  try {
    if (!ensureOwnUser(req, res)) {
      return;
    }

    const user = await User.findById(req.userId).select('name email');
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    const since = new Date();
    since.setDate(since.getDate() - 7);

    const logs = await MoodLog.find({
      userId: req.userId,
      createdAt: { $gte: since },
    })
      .select('moodLevel score dateKey')
      .sort({ createdAt: -1 })
      .lean();

    const totalEntries = logs.length;
    const moods = logs.filter((item) => item.moodLevel);
    const avgMood = moods.length
      ? (moods.reduce((sum, item) => sum + item.moodLevel, 0) / moods.length).toFixed(2)
      : 'N/A';
    const avgScore = totalEntries
      ? Math.round(logs.reduce((sum, item) => sum + (Number(item.score) || 0), 0) / totalEntries)
      : 'N/A';

    const entriesList = logs
      .slice(0, 7)
      .map((item) => `<li>${escapeHtml(item.dateKey || '-')}: mood ${item.moodLevel || '-'}, score ${item.score || 0}</li>`)
      .join('');

    const reportHtml = `
      <p><strong>Period:</strong> Last 7 days</p>
      <p><strong>Entries logged:</strong> ${totalEntries}</p>
      <p><strong>Average mood level:</strong> ${avgMood}</p>
      <p><strong>Average score:</strong> ${avgScore}</p>
      <p><strong>Recent entries:</strong></p>
      <ul>${entriesList || '<li>No entries this week.</li>'}</ul>
    `;

    await sendWeeklyReportEmail({
      to: user.email,
      name: user.name,
      reportHtml,
    });

    res.json({ message: 'Weekly report email sent.' });
  } catch (err) {
    console.error('Weekly report email error', describeError(err));
    res.status(500).json({ error: 'Unable to send weekly report email' });
  }
});

module.exports = router;
