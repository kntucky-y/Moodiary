// Groq shut down llama-3.3-70b-versatile on 2026-08-16; this is its replacement.
const GROQ_MODEL = process.env.GROQ_MODEL || 'openai/gpt-oss-120b';

// gpt-oss models think before answering, and max_tokens counts that thinking.
const REASONING_HEADROOM = 1024;

const groqModelOptions = (maxTokens, model = GROQ_MODEL) =>
  model.startsWith('openai/gpt-oss-')
    ? {
        model,
        max_tokens: maxTokens + REASONING_HEADROOM,
        reasoning_effort: 'low',
        include_reasoning: false,
      }
    : { model, max_tokens: maxTokens };

module.exports = { GROQ_MODEL, groqModelOptions };
