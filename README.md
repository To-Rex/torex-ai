# Torex AI

[![CI](https://github.com/To-Rex/torex-ai/actions/workflows/ci.yml/badge.svg)](https://github.com/To-Rex/torex-ai/actions/workflows/ci.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Platform](https://img.shields.io/badge/platform-iOS%20%7C%20Android-lightgrey)]()
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

> Ko‘p provayderli, local-first AI ish maydoni — iOS va Android uchun Flutter’da.

Torex AI — bu bir joyda OpenAI, Claude, Gemini, DeepSeek, Grok va o‘zingizning
OpenAI-mos serveringiz bilan ishlash imkonini beruvchi, to‘liq mahalliy (offline-first)
ish stoli. Login, obuna yoki majburiy backend yo‘q: suhbatlar qurilmada qoladi,
API kalitlar esa Keychain / Keystore ichida shifrlanadi.

<p align="center">
  <em>O‘zbekcha · Русский · English</em>
</p>

---

## Imkoniyatlar

| Soha | Tafsilot |
| --- | --- |
| **Provayderlar** | **Deploy** (DeepSeek V4.1 Flash 1017, GLM 5.3 Flash), OpenAI, Anthropic Claude, Google Gemini, DeepSeek, xAI Grok, Mistral, OpenRouter + cheksiz moslashtirilgan OpenAI-mos provayderlar |
| **Konfiguratsiya** | API kalit, asosiy URL, qo‘shimcha sarlavhalar, model ro‘yxati, so‘rov vaqti |
| **Streaming** | SSE orqali real vaqtda javob, to‘xtatish tugmasi, qayta yaratish |
| **Fikrlash (reasoning)** | Deploy kabi modellarning ichki fikrlash zanjiri alohida yig‘iladigan blokda, darajani tanlash (`none`…`max`) |
| **Markdown** | Sarlavhalar, ro‘yxatlar, jadvallar, iqtiboslar, havolalar, sintaksis rangli kod bloklari, nusxalash |
| **Suhbatlar** | Tarix, loyihalar, jildlar, qidiruv, qadash, arxivlash, ko‘chirish, nom o‘zgartirish |
| **Fayllar** | Rasm, PDF, kod va matn biriktirish (5 tagacha), vision modellarga rasm, matn ajratib olish |
| **Variantlar** | Har bir javobga qo‘shimcha variant yaratish va ular orasida almashish |
| **Promptlar** | 10 tayyor shablon + o‘zingiznikini yaratish, tahrirlash, statistika |
| **Zaxira** | JSON import/eksport va to‘liq zip snapshot (baza + fayllar + sozlamalar) |
| **Formula** | LaTeX `$inline$` va `$$blok$$` ko‘rinishida |
| **Suhbatdan o‘rganish** | Yozish uslubingizni o‘rganib, javoblarni moslashtiradi — faqat qurilmada, o‘chirish mumkin |
| **PDF savol-javob** | Hujjat sahifalarga bo‘linadi, faqat savolga mos qismlar yuboriladi, javob bet raqamini ko‘rsatadi |
| **Veb-qidiruv** | Provayder o‘zi qidira olsa — o‘zi; aks holda Tavily / Brave / SearXNG. Manbalar javob ostida |
| **Ovozli o‘qish** | Har bir javobni ovoz chiqarib tinglash: pauza, jumla bo‘yicha o‘tish, tezlik |
| **Saqlanganlar** | Muhim javoblarga yulduzcha — suhbat bilan birga saqlanadi |
| **Suhbat ichida qidiruv** | Shu suhbatdagi xabarlar orasidan izlash, mosliklar sanog‘i bilan |
| **Xarajat** | Tokenlar (kiruvchi/chiquvchi) va model bo‘yicha taxminiy summa |
| **Ulashish** | Android'da boshqa ilovadan matn yoki rasmni Torex'ga yuborish |
| **Maxfiylik** | Local-first (Drift/SQLite), kalitlar platforma keychain’ida, telemetriya yo‘q |
| **Lokalizatsiya** | O‘zbekcha (standart), Русский, English — qayta ishga tushirmasdan almashadi |
| **Mavzular** | Light, Dark, Night (OLED), System — silliq o‘tishlar, doimiy saqlash |
| **Dizayn** | Instrument Serif + Inter + JetBrains Mono, iliq za’faron aksent, aurora fonlar, orbita belgisi |

---

## Arxitektura

Feature-first + Clean Architecture. Har bir funksiya o‘z `domain`, `data` va
`presentation` qatlamlariga ega; `core` esa umumiy infratuzilmani saqlaydi.

```
lib/
├── app/                     # Ildiz widget, mavzu/lokalizatsiya ulanishi
├── core/
│   ├── database/            # Drift jadvallar va AppDatabase
│   ├── errors/              # AppFailure taksonomiyasi
│   ├── localization/        # ARB fayllar + generatsiya qilingan AppLocalizations
│   ├── providers/           # Global Riverpod provayderlari, bootstrap
│   ├── security/            # SecureKeyStore (Keychain / Keystore)
│   ├── theme/               # Palette, AppTheme, tipografiya, o‘lchamlar
│   ├── ui/                  # Qayta ishlatiladigan komponentlar
│   └── utils/
└── features/
    ├── chat/                # domain (Chat, Message) · data · presentation
    ├── onboarding/
    ├── projects/            # loyihalar va jildlar
    ├── providers/           # provayderlar, klientlar, sozlamalar
    ├── search/
    └── settings/
```

### Qatlamlar

- **domain** — sof Dart modellari va shartnomalar (`AiProviderClient`, `Chat`, `AppSettings`).
  Hech qanday Flutter yoki ma’lumotlar bazasi importi yo‘q.
- **data** — Drift repozitoriylari va HTTP klientlari. Xatolar `AppFailure` ga
  aylantiriladi, shuning uchun UI hech qachon xom exception ko‘rmaydi.
- **presentation** — Riverpod `Notifier`/`StreamProvider` va widgetlar.

### Holat boshqaruvi

| Provayder | Vazifa |
| --- | --- |
| `appSettingsProvider` | Mavzu, til, shrift, chat parametrlari (Drift’da saqlanadi) |
| `providersProvider` | Provayderlar ro‘yxati (jonli stream) |
| `providerKeysProvider` | Xotiradagi kalitlar xaritasi (kalit mavjudligini tez tekshirish) |
| `chatSummariesProvider` | Suhbatlar ro‘yxati |
| `messagesProvider(chatId)` | Bitta suhbat xabarlari (jonli stream) |
| `chatRuntimeProvider(chatId)` | Streaming holati, bekor qilish, xatolar |
| `activeModelProvider` | Joriy model tanlovi |

### Ma’lumotlar bazasi

Drift + SQLite, WAL va `shareAcrossIsolates`. Indekslar `messages(chat_id, sort_index)`,
`chats(last_message_at)`, `chats(project_id)` va `messages(content)` ustida —
qidiruv va ro‘yxatlar tez ishlaydi.

---

## Provayder arxitekturasi

Yangi provayder qo‘shish uchun `AiProviderClient` ni amalga oshirish kifoya:

```dart
class MyClient extends BaseHttpProvider {
  @override
  String get completionPath => '/v1/complete';

  @override
  Map<String, String> buildHeaders(ProviderConnection c) => {
    'Authorization': 'Bearer ${c.apiKey}',
  };

  @override
  Object bodyFor(CompletionRequest r, ProviderConnection c) => r.toJson();

  @override
  StreamDelta? decodeEvent(Map<String, dynamic> json) =>
      StreamDelta(content: json['text'] as String?);
}
```

`BaseHttpProvider` SSE tahlili, bekor qilish, timeout va HTTP xatolarini
`AppFailure` ga aylantirishni o‘z zimmasiga oladi.

### Deploy

[Deploy](https://deploy.com) — ochiq frontier modellarni OpenAI-mos API orqali
beruvchi servis. Sozlamalarda tayyor holda keladi:

| Maydon | Qiymat |
| --- | --- |
| Provayder | Deploy |
| Baza URL | `https://api-cdn.deploy.com/api/v1` |
| Model | `deepseek-ai/deepseek-v4.1-flash-1017` |
| Kalit | [portal.deploy.com](https://portal.deploy.com/?api_keys=1) dan |

Deploy fikrlashni `reasoning_content` orqali oqim bilan yuboradi; ilova uni
javobdan ajratib, yig‘iladigan «Fikrlash jarayoni» blokida ko‘rsatadi.
`reasoning_effort` (`none`, `low`, `high`, `max`) provayder sozlamalarida
tanlanadi va faqat qo‘llab-quvvatlaydigan modellarga yuboriladi.

Qo‘llab-quvvatlanadigan dialektlar:

- **OpenAI / Deploy** — `/chat/completions`, `choices[0].delta.content` va
  `reasoning_content`. Deploy `/api/v1` prefiksi bilan ishlaydi; baza URL
  oxirigacha saqlanadi.
- **Anthropic** — `/messages`, `content_block_delta`, `anthropic-version` sarlavhasi
- **Gemini** — `:streamGenerateContent?alt=sse`, `candidates[].content.parts[].text`
- **Custom** — istalgan OpenAI-mos endpoint

---

## Yangi imkoniyatlar (1.3)

- **Fayl biriktirish** — rasm, PDF, kod, matn. Rasm vision modellarga ketadi,
  matn har qanday modelga ajratib beriladi.
- **Javob variantlari** — bitta savolga bir nechta javob, "2 / 3" hisoblagichi bilan.
- **Promptlar kutubxonasi** — tayyor shablonlar, o‘z promptingizni saqlash.
- **Arxiv va statistika** — arxivlangan suhbatlar va token statistikasi.
- **To‘liq zaxira** — zip ichida baza, fayllar va sozlamalar.

## Demo kalit va maxfiylik

**Demo kalit.** Ilova Deploy provayderi uchun umumiy kalit bilan ham ishlashi
mumkin, shunda yangi foydalanuvchi darhol sinab ko‘radi. Kalit hech qachon
repozitoriyga yozilmaydi:

```bash
# Variant 1 — to‘g‘ridan-to‘g‘ri build vaqtida
flutter build ipa --dart-define=DEPLOY_DEMO_KEY="$DEPLOY_DEMO_KEY"

# Variant 2 — lokal fayl orqali (git-ignored)
cp .env.demo.example .env.demo   # kalitni kiriting
./tool/prepare_demo_key.sh
```

Foydalanuvchi o‘z kalitini kiritsa, u **har doim** demo kalitdan ustun turadi.

**Qidiruv kaliti.** Tavily kaliti ham xuddi shu yo'l bilan beriladi:

```bash
flutter build ipa \
  --dart-define=TAVILY_DEMO_KEY=tvly-... \
  --dart-define=DEPLOY_DEMO_KEY=...
```

Yoki `.env.demo` ga `TAVILY_API_KEY=` yozib, `./tool/prepare_demo_key.sh`.
Foydalanuvchi o'z kalitini kiritsa — u ustun turadi.

**Maxfiylik.** `ios/Runner/PrivacyInfo.xcprivacy` — kuzatuv yo‘q, ma’lumot
yig‘ilmaydi. Batafsil: ilova ichida **Sozlamalar → Maxfiylik siyosati**.

**Shikoyat.** Har bir AI javobida bayroq tugmasi bor; shikoyat qurilmada
saqlanadi va `torex.amaki@icloud.com` manziliga yuboriladi.

## Hujjatlar

| Fayl | Mazmuni |
| --- | --- |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Qatlamlar, holat, ma’lumotlar bazasi, streaming |
| [docs/ADDING_A_PROVIDER.md](docs/ADDING_A_PROVIDER.md) | Yangi provayder qo‘shish (3 yo‘l) |
| [docs/DESIGN.md](docs/DESIGN.md) | Rang, tipografiya, komponentlar, a11y |
| [docs/SECURITY.md](docs/SECURITY.md) | Kalitlar, tarmoq, ma’lumotlar himoyasi |
| [docs/QA_CHECKLIST.md](docs/QA_CHECKLIST.md) | Qo‘lda tekshirish ro‘yxati |
| [docs/RELEASE.md](docs/RELEASE.md) | Do‘konga chiqarish: imzo, aktivlar, formalar |
| [docs/STORE_LISTING.md](docs/STORE_LISTING.md) | Do‘kon matnlari (tayyor) |
| [docs/PRIVACY.md](docs/PRIVACY.md) | Maxfiylik siyosati (ommaviy) |
| [CHANGELOG.md](CHANGELOG.md) | Versiya tarixi |

## Ishga tushirish

```bash
git clone https://github.com/To-Rex/torex-ai.git
cd torex-ai
flutter pub get
dart run build_runner build          # Drift kodini generatsiya qilish
flutter gen-l10n                     # Tarjimalarni generatsiya qilish

flutter run                          # qurilmada
flutter test                         # barcha testlar
flutter build ipa --release          # iOS
flutter build appbundle --release    # Android
```

Talablar: Flutter 3.35+, Dart 3.9+, Xcode 16+ / Android SDK 23+.

### Testlar

```bash
flutter test                                       # 101 test
flutter test --tags golden --update-goldens
flutter test tool/generate_icons_test.dart         # launcher ikonkalari
flutter test tool/generate_launch_image_test.dart  # splash tasviri
```

Qamrov:

- **data** — SSE tahlili, OpenAI/Anthropic/Gemini dialektlari, progressiv
  yetkazish, bekor qilish, HTTP xato xaritasi, haqiqiy socket orqali lokal server
- **repositories** — CRUD, kaskad o‘chirish, qidiruv, loyiha ajratish, sozlama
  seriyalashtirish
- **integration** — to‘liq send → stream → persist oqimi, stop, regenerate,
  edit-and-resend, kalit yo‘qligi, til/mavzu almashinuvi
- **widget/golden** — har bir asosiy ekran uch mavzuda va uch tilda
  (`golden` tegi bilan belgilangan; CI'da emas, UI o‘zgarishidan keyin qo‘lda
  `flutter test --tags golden --update-goldens` orqali yangilanadi)
- **localization** — uchala ARB kalit/placeholder/ICU izchilligi

---

## Lokalizatsiya

Barcha matnlar `lib/core/localization/l10n/*.arb` fayllarida. Yangi satr qo‘shish:

1. Uchala ARB faylga kalit qo‘shing.
2. `flutter gen-l10n` ni ishga tushiring.
3. `context.l10n.yangiKalit` orqali foydalaning.

O‘zbek lotin alifbosidagi `o‘`, `g‘`, `ʻ` belgilari Inter shriftida to‘liq
qo‘llab-quvvatlanadi. Til almashganda `MaterialApp.locale` yangilanadi —
qayta ishga tushirish talab qilinmaydi.

## Mavzular

`Palette` — `ThemeExtension`, uchta to‘liq palitra (light/dark/night) va to‘rtta
aksent. `AnimatedTheme` orqali 320 ms silliq o‘tish. Tanlov Drift’dagi `settings`
jadvalida saqlanadi, shuning uchun sovuq startda ham darhol tiklanadi.

## Xavfsizlik

- API kalitlar `flutter_secure_storage` orqali Keychain (iOS) va Keystore (Android).
- Kalitlar hech qachon Drift bazasiga yoki loglarga yozilmaydi.
- `allowBackup=false` (Android) — bulutli zaxira nusxasiga tushmaydi.
- Barcha so‘rovlar to‘g‘ridan-to‘g‘ri provayderga ketadi; vositachi server yo‘q.

## Litsenziya

Shaxsiy va tijoriy foydalanish uchun. Shriftlar: Inter (OFL), Instrument Serif
(OFL), JetBrains Mono (OFL).
