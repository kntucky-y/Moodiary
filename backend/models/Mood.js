const mongoose = require('mongoose');

const moodLogSchema = new mongoose.Schema(
  {
    userId: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    dateKey: { // YYYY-MM-DD
      type: String,
      required: true,
    },
    moodLevel: { // 1=Terrible, 2=Bad, 3=Okay, 4=Good, 5=Excellent, null=none chosen
      type: Number,
      default: null,
      min: 1,
      max: 5,
    },
    activities: {
      type: [String],
      default: [],
    },
    // moodLevelScore = points for the chosen mood level (auto-computed by server)
    moodLevelScore: {
      type: Number,
      default: 0,
    },
    // activityScore = sum of activity scores (sent by calendar)
    activityScore: {
      type: Number,
      default: 0,
    },
    // moodScore = moodLevelScore + activityScore
    moodScore: {
      type: Number,
      default: 0,
    },
    // taskScore = points earned from daily task completions (sent by home)
    taskScore: {
      type: Number,
      default: 0,
    },
    // The finished tasks behind taskScore, so every device shows the same ones
    completedTasks: {
      type: [{ _id: false, title: String, points: Number }],
      default: [],
    },
    // score = moodScore + taskScore (combined total, computed by server)
    score: {
      type: Number,
      default: 0,
    },
  },
  { timestamps: true }
);

// One log per user per day
moodLogSchema.index({ userId: 1, dateKey: 1 }, { unique: true });

module.exports = mongoose.model('MoodLog', moodLogSchema);
