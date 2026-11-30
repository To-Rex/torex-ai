# Manual QA checklist

Run through this on a real device before shipping. Every item maps to a
function that the automated suite cannot fully cover.

## First launch

- [ ] App opens in **Uzbek**, in the theme the OS is using.
- [ ] Splash shows the leaf mark and hands off to onboarding without a white flash.
- [ ] Language page: switching to Русский / English updates the copy immediately.
- [ ] Continuing through the three value pages keeps the chosen language.
- [ ] "Start creating" lands on Home in the same language.
- [ ] Killing and relaunching skips onboarding.

## Providers

- [ ] Settings → AI providers lists all seven built-ins with a "Built-in" tag.
- [ ] Adding an OpenAI key enables the toggle and shows the model count.
- [ ] "Test connection" reports success with a valid key and a localized
      failure (not a raw exception) with an invalid one.
- [ ] Custom provider with a bad URL shows `errorInvalidUrl`.
- [ ] Adding a model row persists after leaving and returning.
- [ ] Extra headers appear on the request (check with the mock server logs).
- [ ] Deleting a key keeps the provider but disables selection.
- [ ] Adding `http://127.0.0.1:8787/v1` (mock server) needs no key.

## Deploy and reasoning

- [ ] Settings → AI providers lists **Deploy** between OpenAI and Claude.
- [ ] A Deploy key enables the toggle and shows "3 models".
- [ ] DeepSeek V4.1 Flash 1017 appears in the model picker with a readable label.
- [ ] Sending a prompt shows "Thinking…" and a growing reasoning trace first.
- [ ] The answer then streams separately; the trace collapses automatically.
- [ ] Tapping the trace expands it; tapping again collapses it.
- [ ] Copy response copies only the answer, never the reasoning.
- [ ] After a restart the conversation still shows the trace (collapsed).
- [ ] Reasoning effort chips appear in the provider editor and persist.
- [ ] Choosing "Off" (`none`) removes `reasoning_effort` from the request.
- [ ] A paused organisation (HTTP 405) shows the localized credit message,
      not a generic error.
- [ ] Deploy requests reach `https://api-cdn.deploy.com/api/v1/chat/completions`.
- [ ] Existing OpenAI chats keep working after the upgrade (Path `/v1`).

## Chat

- [ ] Sending a message shows the user bubble immediately.
- [ ] The assistant answer **types in progressively**, not all at once.
- [ ] While streaming, the stop button replaces send.
- [ ] Tapping stop keeps the partial answer and marks it "Response stopped".
- [ ] Code blocks are syntax highlighted, horizontally scrollable and copyable.
- [ ] Long-press a user message → edit → resend replaces the following turns.
- [ ] Regenerate on the last answer produces exactly one assistant reply.
- [ ] Copy response places the raw markdown on the clipboard.
- [ ] Scroll up during streaming and the view stops auto-following; the
      "scroll to bottom" pill appears.
- [ ] With no key for the active provider, sending shows a localized hint and
      creates no assistant turn.
- [ ] Airplane mode + send → `errorNetwork`, message marked failed, retry works.

## History

- [ ] The drawer groups conversations into Pinned / Today / Yesterday / Older.
- [ ] Renaming updates the header and the drawer instantly.
- [ ] Pinning moves the chat to the top.
- [ ] Archiving removes it from the list and it can be restored from the menu.
- [ ] Deleting asks for confirmation and removes the messages too.
- [ ] Search finds matches in titles **and** message bodies, with highlighting.
- [ ] Tapping a search result opens that conversation.

## Projects & folders

- [ ] Creating a project with an emoji and colour persists after relaunch.
- [ ] Chats can be moved into a project from the chat long-press menu.
- [ ] Project instructions appear in the request (verify with the mock server).
- [ ] Deleting a project keeps its chats and clears their project link.

## Themes

- [ ] Light / Dark / Night / System each apply instantly.
- [ ] Night mode uses pure black (check in a dark room for OLED bleed).
- [ ] Accent change recolours buttons, selection and the send button.
- [ ] Text size Small/Default/Large rescales the whole UI consistently.
- [ ] Theme survives a cold start.
- [ ] System theme change while the app is open (and set to System) repaints.

## Language

- [ ] Switch uz → ru → en with the app open; no restart, no mixed strings.
- [ ] Every settings row, dialog, empty state and error is translated.
- [ ] Uzbek copy shows `o‘` and `g‘` with typographic apostrophes, not `o'`.
- [ ] Russian plural forms read naturally in counts.
- [ ] Dates/times under messages use the device locale format.

## Data

- [ ] Export produces a JSON file with every chat and message.
- [ ] "Clear chat history" empties the list but keeps providers and settings.
- [ ] "Reset settings" restores the defaults without deleting chats.
- [ ] The About page credits the fonts and opens the licence page.

## Platform polish

- [ ] App icon is the saffron leaf on both platforms, no white border on iOS.
- [ ] Home screen name shows "Torex AI" in all three system languages.
- [ ] Keyboard stays above the composer on both platforms.
- [ ] Safe areas respected on notched iPhones and Android gesture navigation.
- [ ] Back gesture / predictive back returns from a chat to home.
- [ ] iPad / large tablet shows the split layout with a permanent sidebar.
- [ ] VoiceOver / TalkBack reads the send button and message actions sensibly.
- [ ] No overflow stripes at the largest text size.

## Performance

- [ ] Cold start to interactive under 2 s on a mid-range Android device.
- [ ] Scrolling a 500-message chat holds 60 fps.
- [ ] Search over 1 000 messages returns in under 150 ms.
- [ ] Memory stays flat while streaming a long answer.
