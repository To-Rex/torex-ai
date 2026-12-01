# Store listing copy

Ready-to-paste text for App Store Connect and Google Play Console.
Character limits are enforced by each store; the counts below are within them.

---

## App Store (iOS)

**Name** (30 max — 8 used)
```
Torex AI
```

**Subtitle** (30 max — 27 used)
```
Multi-provider AI workspace
```

**Promotional text** (170 max — 141 used)
```
Bring your own API key and use OpenAI, Claude, Gemini, DeepSeek, Grok and Deploy in one calm, private workspace. No account, no subscription.
```

**Keywords** (100 max — 96 used)
```
ai,chat,chatgpt,claude,gemini,deepseek,grok,openai,llm,assistant,coding,markdown,byok,offline
```

**Description**
```
Torex AI is a local-first AI workspace for people who want one calm place for
every model they use.

BRING YOUR OWN KEY
Connect OpenAI, Anthropic Claude, Google Gemini, DeepSeek, xAI Grok, Mistral,
OpenRouter, Deploy, or any OpenAI-compatible endpoint. Add your own base URL,
headers and model list. No account, no subscription, no middleman.

YOUR DATA STAYS YOURS
Chats, projects and attachments live on your device. API keys are stored in the
iOS Keychain, encrypted. Requests go straight from your phone to the provider
you chose — never through our servers. There is no analytics and no tracking.

BUILT FOR REAL CONVERSATIONS
- Real-time streaming with stop, regenerate and edit-and-resend
- Full Markdown: headings, tables, quotes, links and LaTeX formulas
- Syntax-highlighted code blocks you can copy in one tap
- Attach images, PDFs and code; documents are read as text, pictures go to
  vision models
- Generate alternative answers and switch between them
- Reasoning models show their thinking in a separate, collapsible block

ORGANISED THE WAY YOU THINK
Projects, folders, pinning, archiving and full-text search across every message.
A saved prompt library keeps your best instructions one tap away.

MAKE IT YOURS
Light, dark and pure-black night themes. Four accents. Three text sizes.
Uzbek, Russian and English — switch instantly, no restart.

PRIVATE BY DESIGN
No account. No cloud. No tracking. Export everything as JSON or a full zip
backup whenever you like, and delete it just as easily.

Torex AI is not affiliated with OpenAI, Anthropic, Google, xAI or Meta. All
trademarks belong to their owners. You are responsible for the API usage billed
by your chosen provider.
```

**Support URL**
```
https://github.com/To-Rex/torex-ai/blob/main/docs/PRIVACY.md
```

**Marketing URL**
```
https://github.com/To-Rex/torex-ai
```

**Privacy Policy URL**
```
https://github.com/To-Rex/torex-ai/blob/main/docs/PRIVACY.md
```

**Age rating:** 17+ (unrestricted web access is not present, but the app
generates AI text that can be mature). Answer "Yes" to "Does your app contain
user-generated content?" and to "Does your app include AI-generated content?".

**Category:** Productivity (primary), Developer Tools (secondary)

---

## Google Play

Matnlar uz/ru/en uchun Kadr Studio spec'ida yoziladi: `store/kadr.json` →
`listing`. Belgilar soni chegaraga nisbatan tekshirilgan tayyor nusxa
`store/play/store/listing.md` da turadi. Play Console'ga undan ko'chiriladi:
**Main store listing** (en-US) va **Manage translations** (ru-RU, uz).

- Nom: `Torex AI` (8/30)
- Qisqa tavsif: uz 71/80, ru va en 80 dan kam. Brend nomlari qisqa tavsifda
  yo'q, chunki Play metadata qoidasi bo'yicha bu kalit so'z to'plash hisoblanadi.
- To'liq tavsif: provayderlar ro'yxati faqat moslik sifatida va "bog'liq emas"
  izohi bilan keltirilgan. Sarlavhalar bosh harflar bilan yozilmagan.

**Category:** Productivity
**Tags:** AI, Productivity, Developer tools
**Content rating:** Everyone 18+ (AI-generated content)
**Ads:** No
**In-app purchases:** No

---

## Data safety (Google Play) — answers

Play "yig'ish" (collection) deganda ilova qurilmadan tashqariga yuboradigan
har qanday ma'lumotni tushunadi, jumladan foydalanuvchi tanlagan AI
provayderiga ketadigan xabarlarni ham. "Hech narsa yig'ilmaydi" deb belgilash
rad etilish xavfini tug'diradi. Ehtiyotkor va halol javob:

| Question | Answer |
| --- | --- |
| Does your app collect or share any required user data? | **Yes** |
| Is all user data encrypted in transit? | **Yes** (HTTPS to the provider you configure) |
| Do you provide a way for users to request data deletion? | **Yes** — Settings → Data → Clear chats; uninstall removes everything |
| Messages → Other in-app messages | Collected · **not** shared · processed ephemerally · optional · App functionality |
| Photos and videos → Photos | Collected · not shared · ephemeral · optional · App functionality (only images the user attaches) |
| Files and docs | Collected · not shared · ephemeral · optional · App functionality (only files the user attaches) |
| Audio → Voice or sound recordings | **Not collected.** Speech is recognised by the system service (`RecognitionService`); the app receives text |
| Analytics, crash reports, device IDs, location | None |

"Not shared": Play foydalanuvchi o'zi boshlagan, kutilgan uzatishni (o'z kaliti
bilan o'zi tanlagan provayderga so'rov) "sharing" deb hisoblamaydi. Ma'lumot
faqat shu so'rov uchun yuboriladi, ilovaning o'z serveri yo'q.

---

## App privacy (App Store) — answers

**Data Not Collected.**

No tracking. `NSPrivacyTracking` is `false` in `PrivacyInfo.xcprivacy` and
`NSPrivacyCollectedDataTypes` is empty, which matches the binary.

---

## Screenshots map

| Slot | File |
| --- | --- |
| iPhone 6.7" (1290×2796) | `store/ios_6.7/01_home.png` … `05_home_en.png` |
| iPhone 6.5" (1242×2688) | `store/ios_6.5/…` |
| Google Play phone (1080×1920, alpha yo'q) | `store/play/<uz\|ru\|en>/android/01…04.png` |
| Play feature graphic (1024×500) | `store/play/store/<til>/feature-graphic-1024x500.png` |
| Play icon (512×512) | `store/play/store/icon-play-512.png` |

Order: home, conversation, projects, privacy, English home.

Regenerate with:
```bash
./tool/fetch_store_fonts.sh                      # bir marta: emoji shrifti
flutter test test/store_screenshots_test.dart    # iOS kadrlari + Android xom ekranlari
node ~/own_projects/kadr-studio/scripts/cli.mjs shots store/kadr.json --out store/play --no-project
```

Play 2:1 dan uzun skrinshotni qabul qilmaydi, shuning uchun Android ekranlari
to'g'ridan-to'g'ri emas, Kadr Studio kadri ichida (1080×1920) yuklanadi.

---

## Review notes (paste into "Notes for Review")

```
Torex AI is a bring-your-own-key client. It ships no content of its own.

A demo Deploy key is bundled so the reviewer can try a real conversation
without entering anything: open the app, accept the AI notice, and tap
"Start your first chat". The Deploy provider is already configured.

Every AI answer has a flag button that opens a report sheet; reports are stored
on the device and can be sent to torex.amaki@icloud.com. The AI disclaimer is
shown before the first conversation.

No account is required and no data leaves the device except the request the
user sends to the provider they configured.
```
