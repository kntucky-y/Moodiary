const express = require('express');
const router = express.Router();
const auth = require('../middleware/auth');
const { createRateLimiter } = require('../middleware/rate_limit');
const { sendError } = require('../utils/errors');
const MoodLog = require('../models/Mood');

const moodWriteLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 30,
  message: 'Too many mood updates. Please slow down and try again.',
  keyGenerator: (req) => `mood:${req.userId || req.ip}`,
});

// GET /api/moods — all logs for the authenticated user
router.get('/', auth, async (req, res) => {
  try {
    const logs = await MoodLog.find({ userId: req.userId }).sort({ dateKey: 1 });
    res.json(logs);
  } catch (err) {
    sendError(res, err);
  }
});

// Points per mood level: index 0 = Terrible … index 4 = Excellent
const MOOD_LEVEL_POINTS = [5, 10, 20, 35, 50];

const isValidTask = (task) =>
  typeof task?.title === 'string' &&
  task.title.trim().length > 0 &&
  task.title.length <= 200 &&
  Number.isInteger(task.points) &&
  task.points >= 1 &&
  task.points <= 20 &&
  typeof task.done === 'boolean';

// Counts each task once. The points change in the same step as the list, so two
// devices, or two quick taps, cannot overwrite each other.
const setTaskDone = async (userId, dateKey, { title, points, done }) => {
  const day = { userId, dateKey };
  await MoodLog.updateOne(day, { $setOnInsert: day }, { upsert: true });
  const saved = (await MoodLog.findOne(day)).completedTasks.find((t) => t.title === title);
  const updated = done
    ? await MoodLog.findOneAndUpdate(
        { ...day, 'completedTasks.title': { $ne: title } },
        { $push: { completedTasks: { title, points } }, $inc: { taskScore: points, score: points } },
        { returnDocument: 'after' }
      )
    : saved &&
      (await MoodLog.findOneAndUpdate(
        { ...day, 'completedTasks.title': title },
        {
          $pull: { completedTasks: { title } },
          $inc: { taskScore: -saved.points, score: -saved.points },
        },
        { returnDocument: 'after' }
      ));
  return updated || MoodLog.findOne(day);
};

// POST /api/moods — partial upsert.
//   Home  sends: { dateKey, moodLevel }  or  { dateKey, taskScore }
//          or   { dateKey, task: { title, points, done } }
//   Calendar sends: { dateKey, moodLevel, activities, activityScore }
//   Server always auto-computes moodLevelScore, moodScore, score.
router.post('/', auth, moodWriteLimiter, async (req, res) => {
  const { dateKey, moodLevel, activities, activityScore, taskScore, task } = req.body;

  if (!dateKey) {
    return res.status(400).json({ error: 'dateKey is required' });
  }

  if (typeof dateKey !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(dateKey)) {
    return res.status(400).json({ error: 'dateKey must be YYYY-MM-DD' });
  }

  if (task !== undefined && !isValidTask(task)) {
    return res.status(400).json({ error: 'Invalid task' });
  }

  try {
    if (task) return res.json(await setTaskDone(req.userId, dateKey, task));

    const existing = await MoodLog.findOne({ userId: req.userId, dateKey });

    const newMoodLevel      = moodLevel      !== undefined ? moodLevel      : (existing?.moodLevel      ?? null);
    const newActivities     = activities     !== undefined ? activities     : (existing?.activities     ?? []);
    const newActivityScore  = activityScore  !== undefined ? activityScore  : (existing?.activityScore  ?? 0);
    const newTaskScore      = taskScore      !== undefined ? taskScore      : (existing?.taskScore      ?? 0);
    const newMoodLevelScore = MOOD_LEVEL_POINTS[(newMoodLevel - 1)] ?? 0;
    const newMoodScore      = newMoodLevelScore + newActivityScore;
    const newScore          = newMoodScore + newTaskScore;

    const log = await MoodLog.findOneAndUpdate(
      { userId: req.userId, dateKey },
      { moodLevel: newMoodLevel, activities: newActivities, moodLevelScore: newMoodLevelScore, activityScore: newActivityScore, moodScore: newMoodScore, taskScore: newTaskScore, score: newScore },
      { upsert: true, returnDocument: 'after' }
    );
    res.json(log);
  } catch (err) {
    sendError(res, err);
  }
});

module.exports = router;


module.exports = router;
