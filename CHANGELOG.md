# Changelog

All notable changes to Torex AI are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [1.9.0] — 2026-12-02

### Added — the app learns how you write
- **On by default.** The first reply after a few conversations is already
  shaped to the reader: length, structure, register, language, recurring
  subjects.
- **Computed entirely on the device.** No model call, no upload, no vector
  store: `StyleAnalyzer` is counting and arithmetic over the reader's own
  messages. The profile lives in the same local database as the chats, so
  export, backup and "delete everything" treat it identically.
- **Form, never beliefs.** Traits describe how someone writes — "short
  questions", "prefers lists", "writes in Uzbek" — and each carries the
  measurement behind it. The analyser cannot and does not infer opinions, and a
  test asserts that no trait id outside the form vocabulary can ever appear.
- **Editable and erasable.** A dedicated screen shows every trait with its
  evidence, lets the guide be rewritten by hand, and offers Refresh and Delete.
  Turning the switch off **deletes** the profile rather than pausing it, and
  deleting all chats clears it too, because the inference came from them.
- Confidence is drawn as a bar, not a percentage, and a small sample is labelled
  provisional: the interface never claims more certainty than the data supports.

### Notes
- The guide is a handful of lines, because it is paid for on every request.
- A profile built from fewer than eight messages is not produced at all.

## [1.8.0] — 2026-12-02

### Documents: PDFs are now actually readable
- **A real PDF parser**, written in plain Dart on top of `dart:io`'s zlib. The
  alternatives were native (pdfium, which must compile per platform and breaks
  the Linux CI image) or abandoned; this runs identically everywhere and is
  tested against PDFs the test itself generates.
- Handles what people actually attach: Flate-compressed content streams, the
  page tree (so page numbers are real), `ToUnicode` CMaps for Identity-H fonts,
  `MacRomanEncoding`/`WinAnsiEncoding` punctuation, and PDF string escapes.
- **Page-aware retrieval.** Documents are chunked at paragraph and sentence
  boundaries and only the passages that match the question are sent, with the
  page number attached so an answer can cite it. Previously the whole file was
  dumped into every subsequent request, which cost thousands of tokens per turn
  and crowded out the conversation.
- A document sheet shows what was extracted, page by page, with "ask about this
  page" on each. A scan is refused honestly ("no text layer") instead of
  producing noise.

### Cost: useful on a fresh install
- **Published list prices ship with the presets**, per model. The cost view now
  shows money immediately instead of asking the user to look up rates first.
- Prices moved from the provider to the **model**, which is where they belong: a
  provider sells a $2.50 model and a $0.15 model side by side, and a single
  rate per provider was simply wrong.
- Every answer shows its own price in the footer, so the difference between
  models is visible while reading rather than only in a settings screen.

### Notes
- Scans with no text layer are detected and reported; OCR is a separate feature.
- The retriever is lexical, not embedding-based: it needs no model download, no
  vector store and no extra storage, which is the right trade for a local-first
  app. Paraphrased questions are handled less well than keyword ones.

## [1.7.0] — 2026-12-02

Five reader tools, all local-first and none of them requiring setup.

### Read aloud
- Every answer gets a play control. Speech is chunked at sentence boundaries,
  which is what makes the progress ring real: the fraction reflects utterances
  actually finished, not a guess.
- A reading bar above the composer carries pause/resume, seek, sentence skip,
  speed and stop, so the reader never has to scroll back to the answer they are
  hearing.
- Markdown is reduced to prose before it is spoken: code blocks are announced by
  line count instead of spelled out, links keep their label, LaTeX becomes
  "formula", and `%`/`&`/dashes take their spoken form.
- Speed is set in Settings and read from the same preference everywhere.

### Bookmarks
- Star any answer; saved answers collect in a drawer entry with the
  conversation they came from, a clipped preview, and an inline play control.
- Stored on the message rather than copied, so a bookmark keeps its model, its
  sources and its place in the thread.

### Find in chat
- A search field under the header, with a match counter and previous/next
  stepping. The matching message gets a tinted left edge so the reader can see
  why the app jumped there.
- Global search still answers "which chat"; this answers "where in it".

### Cost
- Token counts are now collected from the provider when it reports them
  (`usage`, `usageMetadata`, Anthropic's `message_delta`) and estimated
  otherwise. Input and output are stored separately because they are billed
  differently.
- A Cost screen totals the workspace for today / 7 days / all time, with a
  per-model breakdown and an input-vs-output ratio bar.
- Pricing is per provider (`$ / 1M` input and output) in the provider editor.
  No price means the screen shows tokens and "—", never a fake `$0.00`. Every
  figure is labelled as an estimate, because only the provider's invoice is
  authoritative.

### Share in
- On Android, text, links and images can be shared into Torex from any app. The
  share opens a new conversation with the text staged and the images attached,
  so "share to Torex" means "ask about this".

### Schema
- **v6** adds `messages.bookmarked`, `messages.prompt_tokens`,
  `messages.completion_tokens` and `providers.pricing_json`. Verified against a
  real v5 database: existing conversations survive and gain the new columns.

### Notes
- A missing share channel (tests, an unregistered build) is caught and ignored:
  sharing is a convenience, the chat is the product.
- iOS share needs a Share Extension target configured in Xcode; until then the
  feature is Android-only and everything else is unchanged.

## [1.6.4] — 2026-12-01

### Added
- Settings screenshots for the Web search section, covering the three states a
  user can be in: running on the bundled "Demo key", no key at all, and their
  own key saved. The badge wording is the only signal distinguishing them.

## [1.6.3] — 2026-12-01

### Fixed
- **Search could not be turned on from the home screen.** The globe toggle only
  existed in the in-chat composer, so a first question had no way to be
  grounded. Both composers now share one `toggleWebSearch` helper.
- **A SearXNG with no address counted as a working engine.** `availableEngines`
  treated any SearXNG instance as usable regardless of configuration, so the
  toggle reported success and the request then failed with nothing shown to the
  user. It now requires either a key or, for SearXNG, a non-blank address.

## [1.6.2] — 2026-12-01

### Fixed
- **CI was running the golden suites.** `flutter test --exclude-tags golden
  --exclude-tags live` excludes only the second tag: a repeated flag replaces
  the earlier one. The Linux runner was therefore diffing its own font
  rasterisation against macOS references and failing on 30 screenshots. CI now
  passes one value, `"golden,store,live"`, which also keeps the marketing
  screenshots out.

### Added
- `test/integration/live_search_flow_test.dart` — the feature end to end with a
  real Tavily request: the router decides, the pages are injected into the model
  request, the answer is persisted, and its provenance is read back from the
  transcript. Tagged `live`.

## [1.6.1] — 2026-12-01

### Added
- **Bundled Tavily key.** A build can ship a search key the same way it ships
  the Deploy key: `--dart-define=TAVILY_DEMO_KEY=...` or
  `assets/demo_keys.json`, both git-ignored. The user's own key always wins and
  removing theirs falls back to the bundled one; Settings labels that state
  "Demo key" so it is never ambiguous.
- `test/integration/live_tavily_test.dart` — a real API test, tagged `live` and
  excluded from CI, that verifies search, the bounded context and clean failure
  on a bad key. It skips itself when no credential is present.

### Verified
- A real Tavily request through the app's own engine returned live results.
- The key reaches the built bundle and is read by `SearchKeysController`.

## [1.6.0] — 2026-12-01

### Added
- **Web search, both ways, chosen automatically.** When the selected model can
  browse on the provider's side the answer is requested with
  `web_search_options` (OpenAI-compatible) or a `google_search` tool (Gemini),
  and the provider's own citations are collected. When it cannot, the app
  searches through Tavily, Brave or a self-hosted SearXNG and injects the pages
  as bounded context.
- Capability is declared per model (`serverSearch`) and confirmed once by a
  one-token probe, cached per provider/model. An unsupported field is rejected
  before generation, so probing costs nothing.
- Sources row under every grounded answer: numbered filters, domain, a `+N`
  sheet with snippets, and tap to open the page.
- "Searching the web…" state between sending and the first token.
- Per-conversation globe toggle in the composer; Settings gains a Web search
  section with the engine choice, its key, a SearXNG base URL and the result
  count.
- Search credentials live in the same keychain as provider keys.

### Schema
- v5 adds `messages.search_json` so provenance survives a restart.

### Notes
- Only the last few exchanges of the search context are injected, and results
  are truncated, because every injected page is billed as input tokens.
- Follow-up questions are combined with the previous turn, so "and its price?"
  searches for the thing it refers to.

## [1.5.0] — 2026-12-01

### Play Market'ga tayyorlash
- Galereya ruxsatlari (`READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE`) olib
  tashlandi: rasm tizim Photo Picker'idan, fayl SAF orqali olinadi. Play bu
  ruxsatlar uchun deklaratsiya so'raydi.
- Ovozli kiritish uchun `RecognitionService` so'rovi qo'shildi (Android 11+).
- Ruscha sarlavhalar endi Inter bilan chiqadi: Instrument Serif'da kirill yo'q.
- Play kadrlari Kadr Studio'da: 1080×1920, alpha'siz, uz/ru/en, feature
  graphic va 512 ikonka. Oldingi 1442×3122 kadrlar 2:1 nisbatdan uzun edi.
- Play qisqa tavsifi 95 belgidan 80 dan kam belgiga tushirildi, uz va ru
  matnlari qo'shildi.
- `pubspec.yaml` versiyasi `1.5.0+1` ga keltirildi.

### Added
Release engineering and store assets.

- **Android release signing.** A 4096-bit RSA key (valid to 2054) with a
  `key.properties` (later committed on purpose, see `android/keystore/README.md`); `flutter build appbundle --release` produces a
  correctly signed 74 MB AAB. R8 minification and shrinking enabled with
  hand-written keep rules for the plugins and sqlite3.
- **Store screenshots** rendered by the app at exact store sizes: 1290×2796
  (6.7"), 1242×2688 (6.5") and 1442×3122 (Play phone), five scenes each,
  regenerated by one command.
- **Listing copy** for both stores with character counts, keywords, review
  notes, and the Data Safety / App Privacy answers.
- **Public privacy policy** in `docs/PRIVACY.md`, linked from the listing.
- **Release checklist** in `docs/RELEASE.md` covering signing, versioning,
  forms, review prep and Google's 14-day closed test gate.

### Fixed
- The model chip in the composer showed the global default instead of the
  conversation's pinned model, so a chat answered by DeepSeek displayed
  "gpt-4o". It now mirrors the model that will actually answer.
- The chip could overflow by a fraction of a pixel on narrow layouts; the label
  now shrinks instead of forcing a fixed width.
- `applicationId` was `torexdev.uz.torex_ai`; normalised to `uz.torex.ai` for
  the store listing.

### Note
The demo Deploy key is not committed. It is injected at build time with
`--dart-define=DEPLOY_DEMO_KEY=...`; see `docs/RELEASE.md`.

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
