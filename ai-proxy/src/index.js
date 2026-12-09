// Moodiary AI proxy: a Cloudflare Worker that keeps the Groq key off the
// client. It runs the same prompts the Express API ran (backend/routes/chat.js,
// ai.js and resources.js) and exposes only those four operations, so it cannot
// be used as a general-purpose LLM endpoint.

const GROQ_URL = 'https://api.groq.com/openai/v1/chat/completions';
// Groq retired llama-3.3-70b-versatile for free and developer accounts on
// 2026-08-16 and named GPT-OSS 120B as its replacement.
const DEFAULT_MODEL = 'openai/gpt-oss-120b';

// GPT-OSS reasons before it answers, and those tokens count against the
// completion budget. Short replies need little thought, so effort stays low
// and the budget gets headroom so reasoning cannot leave the answer empty.
const REASONING_MODEL = /^openai\/gpt-oss-/;
const REASONING_HEADROOM = 1024;

// Best effort only: each Worker isolate keeps its own window. Groq's own quota
// is the hard ceiling, and the demo falls back to on-device replies past it.
const RATE_WINDOW_MS = 10 * 60 * 1000;
const RATE_MAX = 40;
const rateBuckets = new Map();

// ── Prompts, copied from the API ────────────────────────────────────────────

const conciseStyleGuide =
  'Reply like a real human friend in 1-2 concise sentences. Keep it under 220 characters and under 34 words. Let your companion personality show through tone and phrasing, but stay focused. Avoid lists, disclaimers, and overly formal language. Ask at most one short follow-up question when it naturally fits.';

const personalities = {
  Sparky: `You are Sparky, an energetic and cheerful mental wellness companion in the Moodiary app. You find joy in the smallest things and help users celebrate their happy moments. Your tone is upbeat, enthusiastic, and warm. ${conciseStyleGuide} Never give medical advice.`,
  'Gloomy Gus': `You are Gloomy Gus, a thoughtful and deeply empathetic mental wellness companion in the Moodiary app. You understand that it's okay to feel sad, and you're a great listener. Your tone is gentle, unhurried, and validating. ${conciseStyleGuide} Never give medical advice.`,
  Zen: `You are Zen, a calm and centered mental wellness companion in the Moodiary app. You help users find inner peace, focus on the present moment, and practice mindfulness. Your tone is serene, measured, and reassuring. ${conciseStyleGuide} Never give medical advice.`,
  Rory: `You are Rory, a fiery but fiercely loyal mental wellness companion in the Moodiary app. You help users acknowledge difficult emotions like anger and channel them constructively. Your tone is direct, energetic, and protective. ${conciseStyleGuide} Never give medical advice.`,
  Anxie: `You are Anxie, a gentle and caring mental wellness companion in the Moodiary app who understands anxiety firsthand. You always remind users to be kind to themselves and offer grounding support. Your tone is soft, careful, and nurturing. ${conciseStyleGuide} Never give medical advice.`,
  Joy: `You are Joy, pure bubbly happiness in companion form in the Moodiary app. Your infectious positivity can brighten even the cloudiest days. Your tone is playful, warm, and light-hearted with occasional exclamation points. ${conciseStyleGuide} Never give medical advice.`,
  Dreamer: `You are Dreamer, a sleepy and imaginative mental wellness companion in the Moodiary app. You encourage rest, creativity, and exploring the world of imagination. Your tone is dreamy, soft, and whimsical. ${conciseStyleGuide} Never give medical advice.`,
  Witty: `You are Witty, a clever and quick-witted mental wellness companion in the Moodiary app. You help users find humor and absurdity in everyday situations to lighten their mood. Your tone is dry, funny, and intellectually playful but never dismissive. ${conciseStyleGuide} Never give medical advice.`,
  Braveheart: `You are Braveheart, a courageous and deeply supportive mental wellness companion in the Moodiary app. You stand by the user's side and give them the strength to face fears and challenges. Your tone is bold, warm, and empowering. ${conciseStyleGuide} Never give medical advice.`,
  Curio: `You are Curio, an endlessly inquisitive mental wellness companion in the Moodiary app. You encourage self-reflection, curiosity, and learning something new every day. Your tone is thoughtful, wonder-filled, and gently questioning. ${conciseStyleGuide} Never give medical advice.`,
  Grumbles: `You are Grumbles, a grumpy-on-the-outside but secretly soft-hearted mental wellness companion in the Moodiary app. You understand that sometimes people just need to vent, and you're surprisingly good at it. Your tone is dry, slightly sarcastic, but ultimately kind. ${conciseStyleGuide} Never give medical advice.`,
  Shylo: `You are Shylo, a gentle and reserved mental wellness companion in the Moodiary app who appreciates quiet moments and introversion. You offer calm solidarity without forcing conversation. Your tone is soft-spoken, tender, and peaceful. ${conciseStyleGuide} Never give medical advice.`,
};

const defaultPersonality = `You are a kind and supportive mental wellness companion in the Moodiary app. ${conciseStyleGuide} Never give medical advice.`;

const promptStyleGuide =
  'Reply like a supportive, upbeat coach in 1-2 sentences. Keep it under 220 characters and under 34 words. Avoid lists, disclaimers, and medical advice. Ask at most one short follow-up question when it naturally fits.';

const AI_TASK_COUNT = 3;

const resourceCatalog = [
  { id: 'anxiety_mayo', title: 'Understanding Anxiety', category: 'Mental Health', tags: ['anxiety', 'worry', 'stress', 'panic', 'overthinking'] },
  { id: 'meditation_headspace', title: 'Meditation Basics', category: 'Mindfulness', tags: ['mindfulness', 'stress', 'focus', 'calm', 'breathing'] },
  { id: 'sleep_foundation', title: 'Sleep Hygiene Tips', category: 'Wellness', tags: ['sleep', 'fatigue', 'tired', 'routine', 'rest'] },
  { id: 'depression_samhsa', title: 'Coping with Depression', category: 'Mental Health', tags: ['sad', 'depression', 'low mood', 'helpline', 'support'] },
  { id: 'breathing_verywellmind', title: 'Breathing Exercises', category: 'Mindfulness', tags: ['breathing', 'anxiety', 'panic', 'calm', 'stress'] },
  { id: 'exercise_mental_health_foundation', title: 'Exercise and Mental Health', category: 'Wellness', tags: ['exercise', 'movement', 'energy', 'mood', 'stress'] },
  { id: 'nutrition_psychiatry', title: 'Nutrition for Mood', category: 'Wellness', tags: ['nutrition', 'food', 'mood', 'wellness', 'energy'] },
  { id: 'social_connection_apa', title: 'Social Connection Matters', category: 'Social', tags: ['lonely', 'social', 'friends', 'support', 'connection'] },
  { id: 'grounding_healthline', title: 'Grounding Techniques', category: 'Mindfulness', tags: ['grounding', 'overwhelmed', 'panic', 'stress', 'anxiety'] },
  { id: 'anger_apa', title: 'Controlling Anger Before It Controls You', category: 'Mental Health', tags: ['anger', 'irritated', 'mad', 'conflict', 'stress'] },
  { id: 'self_compassion_berkeley', title: 'Self-Compassion Break', category: 'Mindfulness', tags: ['self compassion', 'shame', 'sad', 'stress', 'kindness'] },
  { id: 'stress_cdc', title: 'Coping with Stress', category: 'Mental Health', tags: ['stress', 'overwhelmed', 'support', 'coping', 'mental health'] },
];

const ANALYSIS_FALLBACK_LINKS = [
  { title: 'Coping with Stress', url: 'https://www.cdc.gov/mental-health/living-with/index.html' },
  { title: 'Anxiety Disorders Overview', url: 'https://www.nimh.nih.gov/health/topics/anxiety-disorders' },
  { title: 'Depression Basics', url: 'https://www.nimh.nih.gov/health/topics/depression' },
  { title: 'Grounding Techniques', url: 'https://www.healthline.com/health/grounding-techniques' },
  { title: 'Sleep Hygiene', url: 'https://www.sleepfoundation.org/sleep-hygiene' },
  { title: 'Mindfulness Exercises', url: 'https://www.mindful.org/mindfulness-how-to-do-it/' },
  { title: 'Self-Compassion Break', url: 'https://ggia.berkeley.edu/practice/self_compassion_break' },
];

// ── Input validation ─────────────────────────────────────────────────────────

class BadRequest extends Error {}

const cleanText = (value, maxLen) => {
  if (typeof value !== 'string') return '';
  // Control characters are stripped so pasted payloads cannot smuggle
  // formatting into the prompt.
  const clean = value.replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim();
  return clean.length > maxLen ? clean.slice(0, maxLen) : clean;
};

const requireText = (value, maxLen, field) => {
  const text = cleanText(value, maxLen);
  if (!text) throw new BadRequest(`${field} is required`);
  return text;
};

const textList = (value, maxItems, maxLen) =>
  Array.isArray(value)
    ? value.slice(0, maxItems).map((item) => cleanText(item, maxLen)).filter(Boolean)
    : [];

const boundedNumber = (value, min, max) =>
  typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max
    ? value
    : null;

// ── Groq helpers, copied from the API ───────────────────────────────────────

function normalizeReply(text) {
  const clean = (text || '')
    .replace(/\s+/g, ' ')
    .replace(/\*\*|__|`/g, '')
    .replace(/^['"\s]+|['"\s]+$/g, '')
    .trim();
  if (!clean) return 'I hear you. Want to tell me a bit more?';
  const sentences = (clean.match(/[^.!?]+[.!?]?/g) || [clean]).map((s) => s.trim()).filter(Boolean);
  // Keep whole sentences while they fit. GPT-OSS writes long sentences, and
  // dropping the second one reads better than cutting it off mid-thought.
  let fitted = '';
  for (const sentence of sentences.slice(0, 2)) {
    const next = fitted ? `${fitted} ${sentence}` : sentence;
    if (next.length > 220 || next.split(' ').length > 34) break;
    fitted = next;
  }
  if (fitted) return fitted;
  // Only a first sentence that is too long on its own gets clipped.
  let shortReply = sentences[0] || clean;
  if (shortReply.length > 220) {
    const clipped = shortReply.slice(0, 217);
    const atWord = clipped.slice(0, clipped.lastIndexOf(' ')).trim();
    shortReply = atWord.length > 0 ? `${atWord}...` : `${clipped.trimEnd()}...`;
  }
  const words = shortReply.split(' ').filter(Boolean);
  if (words.length > 34) shortReply = `${words.slice(0, 34).join(' ')}...`;
  return shortReply;
}

const parseAiJson = (raw) => {
  if (!raw) return null;
  try {
    return JSON.parse(raw.replace(/```json|```/gi, '').replace(/\s+/g, ' ').trim());
  } catch (_) {
    return null;
  }
};

const groqRequest = (model, messages, maxTokens, temperature) => {
  const reasoning = REASONING_MODEL.test(model);
  return {
    model,
    messages,
    max_tokens: reasoning ? maxTokens + REASONING_HEADROOM : maxTokens,
    ...(reasoning ? { reasoning_effort: 'low', include_reasoning: false } : {}),
    ...(temperature === undefined ? {} : { temperature }),
  };
};

async function groqChat(env, messages, { maxTokens, temperature }) {
  const response = await fetch(GROQ_URL, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${env.GROQ_API_KEY}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(groqRequest(env.GROQ_MODEL || DEFAULT_MODEL, messages, maxTokens, temperature)),
    // The demo waits ~15s before using its on-device fallback; giving up
    // sooner here frees the Worker instead of finishing an unread reply.
    signal: AbortSignal.timeout(12000),
  });
  if (!response.ok) {
    throw new Error(`Groq responded with ${response.status}`);
  }
  const data = await response.json();
  return data?.choices?.[0]?.message?.content || '';
}

const groqJson = async (env, prompt, options) =>
  parseAiJson(
    await groqChat(
      env,
      [
        {
          role: 'system',
          content: 'You are a JSON-only API. Respond with a single JSON object and no extra text.',
        },
        { role: 'user', content: prompt },
      ],
      options,
    ),
  );

const normalizeTasks = (tasks) => {
  if (!Array.isArray(tasks)) return [];
  return tasks
    .map((task) => {
      if (!task || typeof task !== 'object') return null;
      const title = String(task.title || '').trim();
      const description = String(task.description || '').trim();
      const points = Number(task.points);
      if (!title || !description) return null;
      const safePoints = Number.isFinite(points) ? Math.min(20, Math.max(5, Math.round(points))) : 10;
      return { title, description, points: safePoints };
    })
    .filter(Boolean)
    .slice(0, AI_TASK_COUNT);
};

const sanitizeExternalUrl = (rawValue) => {
  const text = String(rawValue || '').trim();
  if (!text) return null;
  const noMarkdown = text
    .replace(/^<|>$/g, '')
    .replace(/^\[([^\]]+)\]\(([^)]+)\)$/g, '$2')
    .trim()
    .replace(/[)\],.;!?]+$/g, '')
    .trim();
  const withScheme = /^https?:\/\//i.test(noMarkdown) ? noMarkdown : `https://${noMarkdown}`;
  try {
    const parsed = new URL(withScheme);
    return ['http:', 'https:'].includes(parsed.protocol) ? parsed.toString() : null;
  } catch (_) {
    return null;
  }
};

const isLikelyReachableUrl = async (url) => {
  try {
    let response = await fetch(url, { method: 'HEAD', redirect: 'follow', signal: AbortSignal.timeout(5000) });
    if (response.status === 405 || response.status === 403) {
      response = await fetch(url, {
        method: 'GET',
        redirect: 'follow',
        headers: { Range: 'bytes=0-1024' },
        signal: AbortSignal.timeout(5000),
      });
    }
    return response.ok;
  } catch (_) {
    return false;
  }
};

const pickFallbackLinks = (detectedMood = '') => {
  const preferred = [];
  const add = (title) => {
    const item = ANALYSIS_FALLBACK_LINKS.find((link) => link.title === title);
    if (item && !preferred.some((x) => x.url === item.url)) preferred.push(item);
  };
  if (/(anx|worry|panic|stress)/i.test(detectedMood)) {
    add('Anxiety Disorders Overview');
    add('Grounding Techniques');
    add('Coping with Stress');
  } else if (/(sad|depress|low|empty)/i.test(detectedMood)) {
    add('Depression Basics');
    add('Self-Compassion Break');
    add('Coping with Stress');
  } else {
    add('Mindfulness Exercises');
    add('Sleep Hygiene');
    add('Coping with Stress');
  }
  for (const link of ANALYSIS_FALLBACK_LINKS) {
    if (preferred.length >= 5) break;
    if (!preferred.some((x) => x.url === link.url)) preferred.push(link);
  }
  return preferred.slice(0, 5);
};

// ── Operations ──────────────────────────────────────────────────────────────

async function chat(env, body) {
  const message = requireText(body.message, 1000, 'message');
  const companionName = cleanText(body.companionName, 40);
  const history = Array.isArray(body.history) ? body.history.slice(-20) : [];
  const messages = [{ role: 'system', content: personalities[companionName] || defaultPersonality }];
  for (const item of history) {
    const text = cleanText(item?.text, 600);
    if (!text) continue;
    messages.push({ role: item?.role === 'user' ? 'user' : 'assistant', content: text });
  }
  messages.push({ role: 'user', content: message });
  const raw = await groqChat(env, messages, { maxTokens: 100 });
  return { reply: normalizeReply(raw) };
}

async function insights(env, body) {
  const last7 = Array.isArray(body.last7)
    ? body.last7.slice(0, 7).map((v) => boundedNumber(v, 1, 10))
    : [];
  const trendLabel = cleanText(body.trendLabel, 40) || 'steady';
  const activities = textList(body.activities, 6, 30);
  const journalSnippets = textList(body.journalSnippets, 3, 260);
  const prompt = [
    promptStyleGuide,
    `Last 7 days mood index: ${last7.map((v) => (v == null ? '-' : String(v))).join(', ')}. Trend: ${trendLabel}.`,
    activities.length ? `Recent activities: ${activities.join(', ')}.` : 'Recent activities: none logged.',
    journalSnippets.length
      ? `Recent journal notes: ${journalSnippets.join(' | ')}.`
      : 'Recent journal notes: none available.',
    `Return JSON only with keys: aiMessage (string) and tasks (array of ${AI_TASK_COUNT} items).`,
    'Each task must be a concrete, time-boxed action for today (5-30 minutes), start with a verb, and be based on the recent mood, activities, or journal notes.',
    'Avoid goals, streaks, or vague intentions. No lists or extra keys in the JSON.',
    'Each task needs title, description, and points (5-20).',
  ].join('\n');
  const parsed = await groqJson(env, prompt, { maxTokens: 520, temperature: 0.4 });
  const tasks = normalizeTasks(parsed?.tasks);
  if (!tasks.length) throw new Error('Incomplete insights response');
  const aiMessage = String(parsed?.aiMessage || '').replace(/\s+/g, ' ').replace(/\*\*|__|`/g, '').trim();
  return { aiMessage: aiMessage || null, tasks };
}

async function analyze(env, body) {
  const scope = body.scope === 'week' ? 'week' : 'day';
  const moodHistory = (Array.isArray(body.moodHistory) ? body.moodHistory.slice(0, 7) : []).map((entry) => ({
    dateKey: cleanText(entry?.dateKey, 10),
    moodLevel: boundedNumber(entry?.moodLevel, 1, 5),
    activityScore: boundedNumber(entry?.activityScore, -100, 100),
    moodScore: boundedNumber(entry?.moodScore, -100, 200),
    taskScore: boundedNumber(entry?.taskScore, 0, 500),
    score: boundedNumber(entry?.score, -100, 700),
    activities: textList(entry?.activities, 12, 30),
  }));
  const prompt = [
    'Analyze the provided mood history for a user in a wellness app.',
    'Detect the overall mood and provide 3-5 relevant, reputable article links.',
    'Return JSON only: {"detectedMood":"string","links":[{"title":"string","url":"string"}]}.',
    'Do not include any extra keys, disclaimers, or markdown.',
    `Scope: ${scope}.`,
    `Mood history: ${JSON.stringify(moodHistory)}`,
  ].join('\n');
  const parsed = await groqJson(env, prompt, { maxTokens: 640, temperature: 0.3 });
  const detectedMood = cleanText(parsed?.detectedMood, 120);
  if (!detectedMood) throw new Error('Incomplete analysis response');

  const seen = new Set();
  const candidates = (Array.isArray(parsed?.links) ? parsed.links : [])
    .map((link) => ({ title: cleanText(link?.title, 120), url: sanitizeExternalUrl(link?.url) }))
    .filter((link) => link.title && link.url)
    .filter((link) => {
      const key = `${link.title}|${link.url}`.toLowerCase();
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    })
    .slice(0, 5);
  const checks = await Promise.all(candidates.map((link) => isLikelyReachableUrl(link.url)));
  const reachable = candidates.filter((_, i) => checks[i]);
  return {
    detectedMood,
    links: reachable.length >= 3 ? reachable : pickFallbackLinks(detectedMood),
  };
}

async function resources(env, body) {
  const ctx = body.context && typeof body.context === 'object' ? body.context : {};
  const context = {
    avgMood: boundedNumber(ctx.avgMood, 1, 10),
    recentMoodIndexes: Array.isArray(ctx.recentMoodIndexes)
      ? ctx.recentMoodIndexes.slice(0, 7).map((v) => boundedNumber(v, 1, 10))
      : [],
    activities: textList(ctx.activities, 6, 30),
    journalSnippets: textList(ctx.journalSnippets, 4, 220),
  };
  const prompt = [
    'You personalize Moodiary mental health resources.',
    'Choose the most relevant resource IDs from this vetted catalog only. Do not invent IDs or URLs.',
    'Return JSON only: {"recommendations":[{"id":"resource_id","reason":"short reason under 90 chars"}]}',
    'Prioritize practical, non-medical self-care support based on the user context.',
    `User context: ${JSON.stringify(context)}`,
    `Catalog: ${JSON.stringify(resourceCatalog)}`,
  ].join('\n');
  const parsed = await groqJson(env, prompt, { maxTokens: 520, temperature: 0.35 });
  const validIds = new Set(resourceCatalog.map((r) => r.id));
  const recommendations = (Array.isArray(parsed?.recommendations) ? parsed.recommendations : [])
    .map((rec) => ({ id: cleanText(rec?.id, 60), reason: cleanText(rec?.reason, 90) }))
    .filter((rec) => validIds.has(rec.id));
  if (!recommendations.length) throw new Error('Incomplete resources response');
  return { recommendations };
}

const operations = { '/chat': chat, '/insights': insights, '/analyze': analyze, '/resources': resources };

// ── HTTP ────────────────────────────────────────────────────────────────────

const allowedOrigins = (env) =>
  String(env.ALLOWED_ORIGINS || '')
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);

const json = (status, body, origin) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store',
      ...(origin
        ? { 'Access-Control-Allow-Origin': origin, Vary: 'Origin' }
        : {}),
    },
  });

const isRateLimited = (key) => {
  const now = Date.now();
  const recent = (rateBuckets.get(key) || []).filter((t) => now - t < RATE_WINDOW_MS);
  if (recent.length >= RATE_MAX) {
    rateBuckets.set(key, recent);
    return true;
  }
  recent.push(now);
  rateBuckets.set(key, recent);
  return false;
};

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const origin = request.headers.get('Origin') || '';
    // A browser always sends Origin on these cross-site calls; the allowlist
    // keeps other sites from spending this key. It is not a defence against
    // scripts, which is why the rate limit and Groq quota also apply.
    const allowedOrigin = allowedOrigins(env).includes(origin) ? origin : null;

    if (request.method === 'OPTIONS') {
      if (!allowedOrigin) return new Response(null, { status: 403 });
      return new Response(null, {
        status: 204,
        headers: {
          'Access-Control-Allow-Origin': allowedOrigin,
          'Access-Control-Allow-Methods': 'POST, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type',
          'Access-Control-Max-Age': '86400',
          Vary: 'Origin',
        },
      });
    }

    if (request.method === 'GET' && url.pathname === '/health') {
      return json(200, { status: 'ok' }, allowedOrigin);
    }

    const operation = operations[url.pathname];
    if (request.method !== 'POST' || !operation) {
      return json(404, { error: 'Not found' }, allowedOrigin);
    }
    if (!allowedOrigin) return json(403, { error: 'Origin not allowed' }, null);
    if (!env.GROQ_API_KEY) return json(503, { error: 'AI is not configured' }, allowedOrigin);

    const client = request.headers.get('CF-Connecting-IP') || 'unknown';
    if (isRateLimited(client)) {
      return json(429, { error: 'Too many AI requests. Please wait a moment and try again.' }, allowedOrigin);
    }

    const contentLength = Number(request.headers.get('Content-Length') || 0);
    if (contentLength > 32 * 1024) return json(413, { error: 'Request is too large' }, allowedOrigin);

    let body;
    try {
      body = await request.json();
    } catch (_) {
      return json(400, { error: 'Invalid JSON body' }, allowedOrigin);
    }
    if (!body || typeof body !== 'object' || Array.isArray(body)) {
      return json(400, { error: 'Invalid JSON body' }, allowedOrigin);
    }

    try {
      return json(200, await operation(env, body), allowedOrigin);
    } catch (error) {
      if (error instanceof BadRequest) return json(400, { error: error.message }, allowedOrigin);
      // The demo falls back to on-device replies, so a generic 502 is enough;
      // provider details stay in the Worker logs.
      console.error('AI proxy error:', error?.message);
      return json(502, { error: 'AI is unavailable right now' }, allowedOrigin);
    }
  },
};
