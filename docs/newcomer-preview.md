# Newcomer interface preview

This branch contains the newcomer home screen, the direct YouTube-to-dictation flow,
scene selection, subtitle timing improvements, and the server-side preview AI gate.

Run `npm ci` and `npm run dev` for local UI work. Build the Sites Worker with
`node scripts/build-sites.mjs`. When hosting on Sites, provision your own project
and configure its local `.openai/hosting.json`; the live Site binding is not shared.

Set runtime values through your host's secret manager, not the frontend or Git.
For owner-only access to hosted provider keys, set `SPEAKLY_AI_OWNER_ONLY=1` and
`SPEAKLY_DIAGNOSTICS_OWNER_EMAIL`. This relies on identity headers supplied by the
Sites platform, not caller-supplied headers on a generic public server.
Groq uses `GROQ_API_KEY_1` through `GROQ_API_KEY_5` and optional `GROQ_TTS_KEY_INDEX`.
The Render Gemini relay is optional and requires a matching server-side token.
No live credentials, learner data, or database settings are included in this branch.
