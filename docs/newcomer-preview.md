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

## Local UX checks

- Open `/?preview=new` or `/?preview=returning` on the local Vite dev server. These
  scenarios are off in production. Use a fresh browser context for testing;
  opening the dev site without the query restores the previous local progress.
- Check the top of Speakly at 1440×900 and 390×844, including both learner states.
  At 375×667, check that the sample audio button is visible without scrolling.
- Use a real iPhone/Safari and Android/Chrome to check permission granted and
  denied, start/stop, replay, and the 45-second limit. Fake-device tests do not
  establish real microphone behavior.

### Five-minute moderated trial

Share a preview without exposing managed API keys. Let each tester try a scenario
before explaining the interface:

1. **New learner:** “Practice the first sentence, then listen to yourself.”
   Record the first click, whether they reached a recording in 20 seconds, and
   whether they played it back in 30 seconds without requesting an account or key.
2. **Returning learner:** ask them to resume a lesson, continue the five-minute
   routine, then review two due items and return to speaking. Record clicks
   and note whenever they need to use the main menu to recover context.

Ask what told them when to press the mic and whether the instructions felt
excessive. These are acceptance targets, not results from user testing.
