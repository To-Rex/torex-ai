# Changelog

All notable changes to Torex AI are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.4.0] — 2026-11-30

### Added
Store-readiness work: the app now satisfies the review requirements that were
previously missing.

- **Report an answer.** Every assistant reply carries a flag action. The sheet
  collects a structured reason (harmful, sexual, hate, violence, incorrect,
  other) plus an optional note, stores the report locally with a bounded excerpt
  and hands it to the support mailbox through the system share sheet. Settings →
  Report history lists every report with resend and delete.
- **AI disclaimer** on the first conversation, acknowledged once and remembered.
- **Privacy policy** inside the app, describing what is actually stored, where
  keys live and what is never collected.
- **`PrivacyInfo.xcprivacy`** declaring UserDefaults, file timestamp and disk
  space usage, with no tracking and no collected data. Verified present in the
  built app bundle.
- **Demo Deploy key.** A build can ship a shared key for the Deploy provider so a
  reviewer (and a new user) can try the app immediately. The user's own key
  always takes precedence; the demo key is labelled in Settings and in the model
  picker.
- **Support mailboxes:** `torex.amaki@icloud.com` (iOS) and
  `torex.amaki@gmail.com` (Android), replacing the unreachable placeholder.
- **Trademark disclaimer** in About and in the privacy policy.

### Security
- The demo key is never committed. It arrives through
  `--dart-define=DEPLOY_DEMO_KEY=...` or `tool/prepare_demo_key.sh`, which writes
  a git-ignored `assets/demo_keys.json`. Publishing a shared key in a public
  repository would hand it to everyone who clones it.

### Schema
- v4 adds the `reports` table with a migration that preserves existing data.

## [1.3.1] — 2026-11-30

### Fixed
Four defects that could lose data or run up a bill.

- **Restoring a backup left the app dead.** The restore closed the database and
  swapped the file, but nothing reopened it, so every later query failed until a
  manual restart. Providers now watch a `databaseEpochProvider`; after a restore
  it is bumped, every repository rebuilds and all `StreamProvider`s re-subscribe
  against the restored file. The swap is reactive, not a restart.
- **The restore confirmation was the menu label.** It now states, in its own
  words, that every chat, project and setting will be replaced and that the
  action cannot be undone. A failure is reported as a failure and still leaves a
  working app.
- **Attached files were invisible after sending.** The bubble now renders the
  files it carried — thumbnail, name and size, tappable to preview an image.
  A prompt consisting only of a file shows "File sent" instead of an empty
  bubble.
- **Every request re-sent the entire image history.** Pictures are now limited
  to the most recent N user turns (configurable, default 2, 0 disables) plus a
  6 MB per-request budget. Older turns keep their text, so the conversation
  still reads correctly. Documents continue to travel as bounded text.

### Changed
- Attachment storage writes and reads synchronously. They are bounded by the
  20 MB cap, the caller awaited them anyway, and async file I/O in a widget test
  zone never completes — which had made the attachment path untestable.
- Attachment directories are memoised instead of re-entering the platform
  channel on every file operation.

### Tests
- 15 new tests: database epoch and reactive rebuilds, restore close/liveness,
  image-history limits and byte budget, attachment visibility in the transcript.
  186 total.

## [1.3.0] — 2026-11-30

### Added
- **File attachments.** Images, PDFs, code and text files can be attached to a
  prompt (up to five per message, 20 MB each). Bytes are copied into the app's
  storage, text is extracted for any model and images are sent as vision parts.
  Draft files are pruned on the next launch so nothing leaks onto disk.
- **Vision support.** OpenAI-compatible providers receive `image_url` content
  parts, Anthropic receives base64 image blocks and Gemini receives
  `inline_data` parts. Text-only requests are byte-for-byte unchanged.
- **Prompt library.** Ten built-in templates (code review, refactor, unit tests,
  bug hunt, summarize, translate, email, comparison, Uzbek writing and more),
  plus create, edit, delete and usage-ranked ordering. Reachable from the
  composer and from Settings.
- **Answer variants.** Any answer can generate additional alternatives; the
  timeline shows one at a time with a "2 / 3" counter and a tap to cycle.
  Alternatives are stored, never overwritten.
- **Archive screen.** Archived conversations finally have a home, with restore.
- **Statistics.** Chats, messages, tokens, reasoning tokens, projects, folders,
  prompts, attachments, database size and the first-chat date.
- **Per-chat model.** A conversation can pin its own provider and model without
  changing the global selection.
- **Workspace import and full backup.** JSON import restores exported chats
  (duplicating ids instead of overwriting), and a zip snapshot carries the
  database, attachments, prompts and settings for a byte-faithful restore.
- **Voice input** in the composer via the platform speech recogniser.
- **LaTeX** rendering for `$inline$` and `$$block$$` formulas.

### Changed
- Startup now loads settings first and seeds providers, prompts and attachment
  cleanup concurrently, so the first frame appears sooner.
- Android `compileSdk` 37 and `minSdk` 24 for the new plugins.
- iOS photo, microphone and speech-recognition usage strings added.

### Fixed
- `ChatMessage.toJson` had a dangling `else` that emitted `content: null` for
  image messages instead of content parts.
- Golden screenshots are deterministic again: the clock is injected and frozen.

## [1.2.0] — 2026-11-30

### Changed
- **New app icon.** The leaf mark is replaced by an orbit: a single tilted ring
  around a solid core on a saffron tile. It reads clearly down to 20 px and
  stays distinct from the star, diamond and hub glyphs already used for
  providers inside the app.
- One `OrbitPainter` now drives the launcher icon, the splash image, the drawer
  header, the onboarding header and the About page, so the brand cannot drift
  between surfaces. The duplicated leaf painter in `surfaces.dart` is gone.
- `BrandMark` follows the active palette (accent, or ink when monochrome)
  instead of being hard-coded saffron.

### Added
- Android adaptive icon (`mipmap-anydpi-v26`) with a gradient background layer,
  a transparent foreground for every density and a monochrome layer for themed
  icons on Android 13+. Previously the app shipped only legacy square icons, so
  launchers on Android 8+ applied their own shrink-and-crop.

## [1.1.0] — 2026-11-30

### Added
- **Deploy** provider preset (`https://api-cdn.deploy.com/api/v1`) with
  DeepSeek V4.1 Flash 1017, DeepSeek V4.1 Flash and Z.AI GLM 5.3 Flash.
- Reasoning support: the chain of thought streams into a separate, collapsible
  block, is persisted with the message and survives a restart.
- Per-provider `reasoning_effort` (`none` / `low` / `medium` / `high` / `max`),
  forwarded only to models that advertise it.
- `errorInsufficientCredit` for Deploy's 405 "organisation paused" response,
  localized in all three languages.
- Database migration v1 → v2 adding reasoning columns; covered by a test that
  upgrades a real legacy file and checks no history is lost.

### Fixed
- **Base URLs with a version path were corrupted.** `normalizeBase` stripped a
  trailing `/v1`, so OpenAI requests went to `/chat/completions` instead of
  `/v1/chat/completions`, and Deploy's `/api/v1` prefix was destroyed. The full
  path is now preserved and covered by `joinUrl` tests.
- A `null` query map no longer appends a stray `?` to request URLs.

### Compatibility
- Every existing provider, key, chat, message, project, folder and setting is
  preserved by the migration; OpenAI reconnects without changes.

## [1.0.0] — 2026-11-30

First complete release.

### Added

**Providers**
- OpenAI, Anthropic Claude, Google Gemini, DeepSeek, xAI Grok, Mistral and
  OpenRouter presets, all editable.
- Unlimited custom OpenAI-compatible providers.
- Per-provider base URL, extra headers, model list and request timeout.
- Keyless support for loopback and LAN servers (Ollama, LM Studio, llama.cpp,
  vLLM) so local models work without a fake API key.
- "Test connection" with localized success and failure feedback.

**Chat**
- Real-time SSE streaming with progressive rendering and an inline caret.
- Stop mid-answer, keeping the partial reply marked as stopped.
- Regenerate, edit-and-resend, retry after failure, copy response.
- Markdown with headings, lists, tables, block quotes, links and rules.
- Syntax-highlighted, horizontally scrollable code blocks with copy buttons.
- Automatic scrolling that yields as soon as the reader scrolls up.
- Per-chat title and system instruction, editable from the details sheet.

**Organisation**
- Conversation history with pin, archive, rename, move and delete.
- Projects with emoji, accent colour and instructions applied to every chat.
- Folders with add/remove from the chat action sheet.
- Full-text search across titles and message bodies with match highlighting.
- One-shot deep linking from search and project lists into a conversation.

**Personalisation**
- Light, Dark, Night (pure black, OLED) and System themes.
- Four accent palettes: saffron, emerald, indigo, rose.
- Three text sizes, haptics toggle, timestamps, send-on-Enter, streaming toggle.
- Temperature and max-token controls with sensible ranges.

**Localization**
- Uzbek (default), Russian and English, switchable without a restart.
- 442 translated strings per language, with Uzbek as the runtime fallback.
- iOS and Android display names localized.

**Data**
- Local-first SQLite via Drift with indexes tuned for chat lists and search.
- JSON export of every conversation, shareable via the system sheet.
- Clear history and reset settings without touching the other store.

**Quality**
- 101 automated tests: provider dialects, SSE parsing, progressive delivery,
  cancellation, repositories, settings serialization, failure mapping,
  conversation grouping, live language/theme switching, widget rendering,
  and golden screenshots for every main surface.
- Zero analyzer issues under a strict lint set.
- Real-socket integration test against a local HTTP server.

### Security
- API keys stored in Keychain (iOS) / Keystore-backed encryption (Android).
- Keys never written to SQLite, logs or analytics.
- `allowBackup=false` on Android so keys stay out of cloud backups.
- No telemetry; every request goes straight to the chosen provider.
