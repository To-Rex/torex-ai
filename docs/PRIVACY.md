# Privacy Policy — Torex AI

Last updated: 30 November 2026

Torex AI ("the app") is a client for third-party AI providers. This policy
describes what the app does with your data. It matches the code: everything
below can be verified in the repository at
https://github.com/To-Rex/torex-ai

## Summary

- No account, no sign-up, no server of ours.
- Every conversation stays on your device.
- Your API keys live in the platform keychain, encrypted.
- Requests go directly from your device to the provider you configured.
- No analytics, no advertising SDKs, no tracking.

## What is stored on your device

| Data | Where | Why |
| --- | --- | --- |
| Conversations, projects, folders, prompts | SQLite database in the app sandbox | So the app works offline and your history survives a restart |
| Attached files (images, PDFs, code, text) | App support directory | To send them with your prompts and show them in the transcript |
| API keys | iOS Keychain / Android Keystore | To authenticate your requests to the provider you chose |
| Preferences (theme, language, toggles) | SQLite `settings` table | To restore your setup |
| Reports you file about an answer | SQLite `reports` table | So you can review or resend them |

None of this leaves the device unless you explicitly share it.

## What leaves the device

When you send a message, the app makes an HTTPS request to **the provider you
configured** (for example OpenAI, Anthropic, Google, DeepSeek, Deploy, xAI,
Mistral, OpenRouter, or your own endpoint). That request contains the messages
in the current conversation and any attachments you attached. That provider's
own privacy policy then applies to it.

We do not operate a proxy, a relay or a backend. There is no server of ours in
the path.

If you file a report about an answer, nothing is transmitted automatically. The
app saves the report locally and opens the system share sheet; the report is
sent only if you choose a destination in that sheet.

## What we never collect

- Personal data or contact information
- Device identifiers, advertising IDs or fingerprinting signals
- Location
- Usage analytics, crash reports or telemetry
- Any content from your conversations

The app contains no analytics, advertising or tracking libraries. This is
declared in `ios/Runner/PrivacyInfo.xcprivacy` with `NSPrivacyTracking` set to
`false` and no collected data types.

## API keys

Keys are written to the platform keystore:

- **iOS:** Keychain, accessibility `first_unlock_this_device` — unavailable
  before first unlock and never migrated to another device.
- **Android:** RSA-OAEP + AES-GCM backed by the Android Keystore.

They are never written to the SQLite database, to logs, or to a backup the app
creates. Android is configured with `allowBackup="false"` so keys stay out of
cloud backups.

A key that ships with the app for the demo Deploy provider is stored under a
reserved id; a key you enter yourself always takes precedence.

## Your control

- **Delete a conversation:** swipe/long-press → Delete. Its messages and
  attachments are removed.
- **Delete everything:** Settings → Data → Clear chat history.
- **Export:** Settings → Data → export JSON or a full zip backup.
- **Uninstall:** removes the database, attachments and, on iOS, the keychain
  items created by the app.

Deletion is immediate and complete because the data is local.

## Children

The app is not directed to children under 17. We do not knowingly collect
information from children.

## Third-party services

The app integrates with AI providers you choose. Each has its own terms and
privacy policy, and each bills you directly. Torex AI is not affiliated with
OpenAI, Anthropic, Google, xAI or Meta; all trademarks belong to their owners.

## Changes

If this policy changes, the updated date above changes and the new version is
published in the same repository.

## Contact

- iOS / general: **torex.amaki@icloud.com**
- Android: **torex.amaki@gmail.com**
