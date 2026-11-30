# Security model

## Threat model

Torex AI is a local client for third-party AI APIs. It assumes:

- the device itself is trusted once unlocked,
- the platform keychain is trustworthy,
- the network to the provider may be watched unless HTTPS is used.

It does **not** try to defend against a compromised OS or a rooted device; no
app can.

## API keys

| Concern | Mitigation |
| --- | --- |
| At rest | `flutter_secure_storage`: Keychain on iOS/macOS, RSA-OAEP + AES-GCM backed by Keystore on Android |
| Accessibility | iOS items use `first_unlock_this_device` — unavailable before first unlock and never migrated to another device |
| In transit | Keys are sent only to the provider's own base URL, over HTTPS unless the user explicitly configures a local HTTP host |
| In logs | Never logged; the provider editor obscures input and the key is not echoed in error messages |
| In the database | Absent. The `providers` table stores configuration only |
| In backups | Android sets `allowBackup=false`; iOS keychain items are device-bound |
| In memory | Held in a Riverpod notifier for the session; cleared on dispose |

The storage value is additionally base64-obfuscated so a raw key never appears
verbatim in a storage dump. That is defence in depth, not the primary control —
the keystore is.

## Network

- Every request goes directly from the device to the provider the user chose.
  There is no Torex proxy, no analytics endpoint, no crash reporter.
- Provider base URLs must be absolute `http`/`https`; the editor rejects
  anything else with a localized `errorInvalidUrl`.
- Custom headers are user-supplied and applied verbatim, which is required for
  Azure, OpenRouter and self-hosted gateways.
- Request bodies contain only the conversation the user composed plus the system
  instruction they wrote.

## Data at rest

Conversations live in a SQLite file inside the app's sandbox. They are not
encrypted at the application layer: the OS sandbox and full-disk encryption are
the boundary, matching how native notes apps behave. Users who need more can
export and delete from **Settings → Data**.

## Local model servers

Loopback and private-LAN hosts (`localhost`, `127.0.0.1`, `::1`, `192.168.*`,
`10.*`, `*.local`) are allowed to run without an API key because Ollama, LM
Studio and llama.cpp do not require one. This is a deliberate convenience; the
URL is still user-supplied, so the app never silently talks to an unexpected
host.

## Failure handling

Every transport error is normalized into an `AppFailure` kind. Raw provider
bodies are never shown to the user — they can contain key fragments or internal
URLs. The UI shows a localized message and, where relevant, a retry action.

## Reporting

Security issues: `support@torex.ai`.
