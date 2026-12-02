# Architecture

A short, honest map of how Torex AI is built and why.

## Layers

```
presentation   widgets, screens, Riverpod notifiers
     │  depends on ▼
   domain      pure Dart models + contracts (no Flutter, no Drift)
     ▲  implemented by
    data       Drift repositories, HTTP provider clients
```

The dependency arrow never points back up: `domain` knows nothing about SQLite
or `http`, and `data` implementations are injected through Riverpod. That is
what makes the provider clients testable with a stub `http.Client` and the
repositories testable against an in-memory database.

## Feature modules

| Feature | Owns |
| --- | --- |
| `chat` | conversations, messages, streaming runtime, composer |
| `providers` | provider configs, model list, OpenAI/Anthropic/Gemini clients |
| `projects` | projects and folders |
| `search` | full-text search over titles and message bodies |
| `settings` | preferences, appearance, data export |
| `onboarding` | first-run language + value pages |

Cross-feature reads go through `core/providers/app_providers.dart` (settings,
keys, model list) so no feature imports another feature's `presentation` layer
except to navigate to a screen.

## State

Riverpod 3. Everything persistent is a `StreamProvider` over Drift, so the UI
is a function of the database — there is no duplicated in-memory copy to keep in
sync. Ephemeral state (streaming text, in-flight selection) lives in a
`Notifier` family keyed by chat id.

`chatRuntimeProvider(chatId)` owns:

- the active `CancellationToken`
- the partial answer shown while streaming
- the last `AppFailure`
- the send/stop lifecycle

When the notifier is disposed (screen closed), the token is cancelled and the
partial answer is persisted as `MessageState.stopped`.

## Database

SQLite via Drift, schema version 1.

| Table | Notes |
| --- | --- |
| `providers` | config only — credentials live in the keychain |
| `projects`, `folders` | light grouping tables |
| `chats` | `last_message_at` drives list ordering; `pinned` sorts first |
| `messages` | `sort_index` gives a stable order independent of timestamps |
| `settings` | key/value, written as one map per save |

Indexes: `(chat_id, sort_index)`, `(last_message_at)`, `(project_id)`,
`(content)` for LIKE search. `foreign_keys` is enabled on every open so
deleting a chat cascades to its messages.

## Streaming

`BaseHttpProvider` is the only place that knows about SSE. It:

1. opens a streamed request with a per-provider timeout,
2. decodes UTF-8 incrementally and feeds lines to `SseParser`,
3. races each read against the cancellation token so **stop releases the socket
   immediately** instead of waiting for the next byte,
4. falls back to a single buffered JSON document for gateways that do not
   stream,
5. maps every failure (status code, socket, timeout, in-band error) to an
   `AppFailure` kind.

Each provider subclass only implements four things: URL, headers, request body
and how to read one event.

### Reasoning traces

Reasoning models (Deploy's DeepSeek, and any gateway that follows the same
convention) send their chain of thought as `choices[0].delta.reasoning_content`
alongside — not inside — `delta.content`. `StreamDelta` therefore carries
`content` and `reasoning` separately, and `ChatRuntime` keeps two buffers so a
stop mid-thinking still saves what arrived.

The trace is stored in `messages.reasoning_content` with its own token estimate
and rendered by `ReasoningBlock`: collapsed while the answer streams, expandable
afterwards. It is never concatenated into the answer body, so copy, share and
export all see exactly the text the user received as a reply.

`reasoning_effort` is forwarded only when the selected provider declares support
(`ProviderConfig.supportsReasoning`) and a level is configured, so standard
OpenAI requests remain byte-for-byte unchanged.

## Restoring a backup

A restore replaces the SQLite file, which invalidates the open handle. The
sequence is:

1. `AppDatabase.closeForRestore()` completes its `closing` signal, then closes
   streams and the executor. Anything pending fails fast instead of hanging.
2. The file is overwritten and a fresh connection proves it can be read.
3. `databaseEpochProvider` is bumped.

Step 3 is what makes the app reactive: `databaseProvider` watches the epoch and
hands out a new `AppDatabase`, so every repository provider, every `StreamProvider`
and every screen rebuilds against the restored file without a restart. If the
archive turns out to be corrupt the epoch is bumped anyway, so the app comes back
with whatever is on disk rather than staying dead.

## Image budget in requests

Sending every historical picture is both expensive and self-defeating: models
charge per image token and the context window fills with pictures the answer
already described. `_buildRequestMessages` therefore:

- inlines documents as text, always (cheap and bounded),
- attaches images only for the newest `imageHistoryTurns` user turns,
- stops adding images once the per-request byte budget is reached,
- keeps the text of a turn whose image was dropped, and marks it so the model
  knows a picture existed.

## Web search

Search is resolved **before** the answer is requested, because the provider's
capability decides which request to make. `SearchRouter.resolve` implements the
product rule:

```
provider can browse?  →  yes →  send web_search_options, read its citations
                              →  no  →  search ourselves, inject the pages
```

The capability is declared per model (`ProviderModel.serverSearch`) and then
confirmed by `ServerSearchProbe`, which sends a one-token request carrying the
field under test. Providers validate the body before generating, so an
unsupported field is rejected with 400/422 and costs nothing. The answer is
cached per provider/model so it is paid once.

**Client side** tries engines in the user's preferred order and stops at the
first that has credentials: Tavily, Brave, or a self-hosted SearXNG. Each result
is bounded before injection — five pages, 700 characters each — so the token
bill stays predictable. The model is told to cite `[1]`, `[2]` and to say when
the pages do not answer the question.

**Credentials.** A Tavily key can ship with the build, exactly like the Deploy
demo key: `TAVILY_DEMO_KEY` / `assets/demo_keys.json`, git-ignored, loaded at
boot into `SearchKeysController`. A key the user enters always wins; removing it
falls back to the bundled one, which the Settings row labels "Demo key" so the
state is never ambiguous.

**Live testing.** `test/integration/live_tavily_test.dart` exercises the engine
and `test/integration/live_search_flow_test.dart` walks the whole feature —
router, real Tavily request, context injection, persistence, read-back — with
the key from `.env.demo`. Both are tagged `live`, skip themselves without a
credential, and are excluded from CI.

Note the runner's tag semantics: `--exclude-tags a --exclude-tags b` excludes
only `b`, because a repeated flag replaces the previous one. Pass one
comma-separated value instead.

The outcome is stored on the message (`messages.search_json`, schema v5), which
is what lets the transcript show its sources after a restart and lets the reader
distinguish a grounded answer from an unassisted one.

## Personalization

The app learns how the reader writes, **on the device**, from the messages they
have already sent. `StyleAnalyzer` is pure counting -- median message length,
list markers, technical vocabulary, script detection, word frequency -- so there
is no model call, no upload and nothing to synchronise. A provider-side "analyse
this user" approach would mean shipping the entire history somewhere, which is
the one thing the app promises never to do.

Two constraints are enforced in code, not just in the docs. First, traits
describe **form** only: every trait id belongs to a closed vocabulary
(`brief`, `structured`, `code`, `language`, ...) and a test fails if anything
outside it can be produced. Second, the profile must be **erasable**: switching
learning off deletes the stored profile rather than pausing updates, and
deleting all chats clears it, because an inference that outlives its source
material is not "off" in any meaningful sense.

The result is a short block of instructions appended to the system prompt, after
the user's own prompt so an explicit instruction always wins. It is kept to a
few lines because it is paid for on every single request.

## Documents

PDF text extraction is **hand-written**, not a plugin. The candidates were
pdfium bindings (a native build per platform, which also breaks the Linux CI
image) and abandoned packages. `PdfTextExtractor` instead does the four things a
document needs: index objects, walk the page tree so page numbers are real,
inflate Flate-compressed streams with `dart:io`'s zlib, and map glyph codes
through `ToUnicode` CMaps. Simple fonts are decoded through MacRoman or WinAnsi
tables, because reading those bytes as Latin-1 turns a curly quote into a stray
accented letter -- which is exactly what Uzbek and Russian-transliterated copy
is full of.

**Retrieval, not dumping.** A twenty-page PDF in every request costs thousands
of tokens and crowds out the conversation, so the text is chunked at paragraph
and sentence boundaries and only the passages matching the question are sent,
each tagged with its page number. The retriever is lexical rather than
embedding-based: no model download, no vector table, no extra storage -- the
right trade for a local-first app, at the cost of handling paraphrase less well
than keywords.

## Reading tools

**Text to speech** is chunked, not streamed whole. Engines expose no position
inside an utterance, so a long answer spoken as one call gives the UI nothing to
show. The text is split at sentence boundaries (`splitForSpeech`), each chunk is
one platform utterance, and the fraction done is the count of finished chunks --
real progress rather than an animation pretending to be one. Markdown is
flattened first (`stripMarkdownForSpeech`), because a speech engine reads
`**`, `###` and code fences literally.

**Bookmarks live on the message**, not in a separate table. A saved answer keeps
its model, its sources, its variants and its position in the conversation, so
opening one returns the reader to where it was written instead of to a detached
snippet.

**Find in chat** is deliberately separate from the global search screen: one
answers "which conversation", the other "where in this one". The in-chat bar
walks the already-loaded message list, so it costs no query and stays instant.

**Cost** is computed, never recorded. Every message stores its own token counts,
so any range can be re-aggregated without a ledger that could drift out of sync
with deletions. Tokens are exact when the provider reports them and estimated
otherwise; money is always an estimate, since prices are user-entered and the
invoice is the only authority. A model with no price shows tokens and an em
dash rather than a confident `$0.00`.

## Errors

`AppFailure` carries a `FailureKind`, never a user-facing string. The
presentation layer maps the kind onto a localized message
(`localizeFailure`). This keeps the data layer locale-free and guarantees no
English error text leaks into the Uzbek UI.

## Theming

`Palette` is a `ThemeExtension` with four complete palettes (light, dark, night)
and four accents. Widgets read `context.palette`, never hard-coded colors, so
theme switching is a single state change and every surface repaints through
`AnimatedTheme` in 320 ms.

Night mode uses pure black backgrounds and a brighter accent for OLED panels
while keeping contrast within WCAG AA for body copy.

## Localization

Uzbek is the template ARB and the preferred locale, so a missing Russian or
English string falls back to Uzbek rather than English. `test/unit/arb_completeness_test.dart`
fails the build if a key, placeholder or ICU variable drifts between locales.

Uzbek Latin uses typographic apostrophes (`o‘`, `g‘`), and the bundled Inter
variable font covers the full Uzbek character set, including `ʻ` and `’`.
