# Flutter ilovani Play Market va App Store'ga chiqarish

Istalgan Flutter loyihasi uchun bosqichma-bosqich yo'riqnoma.
0–11 — Android build va Play Console, 12 — do'kon rasmlari va matnlari
(Kadr Studio), 13 — App Store.
Har qadam oxirida `[ ]` — bajarilgach `[x]` qiling. Qadamlar tartib bilan.

`<...>` bilan yozilganlarni o'z loyihangiz qiymatiga almashtiring.

---

## 0. Loyiha toza yig'ilishi

```bash
flutter pub get
flutter analyze      # xato bo'lmasligi kerak
flutter test         # testlar bo'lsa — o'tishi kerak
```

- [x] Xatosiz yig'iladi

---

## 1. Ilova nomi

`android/app/src/main/AndroidManifest.xml`:

```xml
<application
    android:label="<Ilova nomi>"
    ...>
```

Bu nom telefonda ikonka ostida ko'rinadi (Play'dagi nom Play Console'da alohida yoziladi).

- [x] Nom to'g'ri

---

## 2. Application ID (bundle id)

`android/app/build.gradle.kts` (yoki `build.gradle`):

```kotlin
android {
    namespace = "<uz.kompaniya.ilova>"
    defaultConfig {
        applicationId = "<uz.kompaniya.ilova>"
    }
}
```

Qoidalar:
- faqat kichik lotin harflari, raqamlar va **nuqta**: `uz.kompaniya.ilova`;
- `-` ishlatmang (Android qabul qilmaydi), `_` dan ham qoching (iOS'da muammo beradi);
- `com.example...` bilan Play qabul qilmaydi.

> ⚠️ `applicationId` Play'ga birinchi yuklangandan keyin **hech qachon o'zgartirib
> bo'lmaydi** — o'zgarsa, bu boshqa ilova hisoblanadi.

Ko'p joyda o'zgartirish kerak bo'lsa (Kotlin paket papkalari, iOS bundle id) —
[`rename`](https://pub.dev/packages/rename) paketi:

```bash
dart pub global activate rename
rename setBundleId --targets android,ios --value "<uz.kompaniya.ilova>"
rename setAppName  --targets android,ios --value "<Ilova nomi>"
```

- [x] Application ID o'rnatildi

---

## 3. Ruxsatlar (permissions)

> ⚠️ Eng ko'p uchraydigan xato: `INTERNET` ruxsati Flutter shablonida faqat
> `src/debug` va `src/profile` manifestlarida bo'ladi. Uni **`src/main`** ga
> qo'shmasangiz, debug'da hammasi ishlaydi, release'da esa ilova internetga
> chiqa olmaydi.

`android/app/src/main/AndroidManifest.xml` — `<application>` dan oldin:

```xml
<manifest ...>
    <uses-permission android:name="android.permission.INTERNET" />
    <!-- faqat ilova haqiqatan ishlatadiganlari: -->
    <!-- <uses-permission android:name="android.permission.CAMERA" /> -->
    <!-- <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" /> -->
    <application ...>
```

Qoidalar:
- faqat kerakli ruxsatlarni qo'shing — ortiqchasi Play tekshiruvida savol tug'diradi;
- ishlatilgan paketlarning (kamera, joylashuv, fayllar, bildirishnomalar)
  README'sidagi Android ruxsatlarini tekshiring;
- maxsus ruxsatlar (`READ_SMS`, `READ_CALL_LOG`, `MANAGE_EXTERNAL_STORAGE`,
  `ACCESS_BACKGROUND_LOCATION`, `QUERY_ALL_PACKAGES`) uchun Play Console'da
  alohida asoslash formasi to'ldiriladi — iloji bo'lsa ishlatmang.

- [x] Ruxsatlar tekshirildi, `INTERNET` `src/main` da

---

## 4. Ilova ikonkasi

[`flutter_launcher_icons`](https://pub.dev/packages/flutter_launcher_icons):

`pubspec.yaml`:

```yaml
dev_dependencies:
  flutter_launcher_icons: ^0.14.0

flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/icon/icon.png"            # 1024×1024 PNG
  adaptive_icon_background: "#FFFFFF"
  adaptive_icon_foreground: "assets/icon/icon_foreground.png"
```

```bash
flutter pub get
dart run flutter_launcher_icons
```

- [x] Ikonka o'rnatildi

---

## 5. Yuklash kaliti (upload keystore) yaratish

Bir marta qilinadi. **Repodan tashqarida**, masalan `~/keys/`:

```bash
mkdir -p ~/keys && cd ~/keys
keytool -genkey -v \
  -keystore <ilova>-upload.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

`keytool` topilmasa — Android Studio ichidagisi:

- macOS: `"/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool"`
- Windows: `"C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"`

So'raladi: parol (2 marta), ism, tashkilot, shahar, davlat kodi (`UZ`).

Play keyinroq **sana xatosi** bersa — `-startdate 2025/01/01` qo'shib qayta yarating.

> ⚠️ **Kalit faylini va parolni yo'qotmang.** Parollar menejeriga va zaxira
> joyga saqlang. Play App Signing (11-qadam) yoqilgan bo'lsa, yo'qolgan kalitni
> Play Console orqali almashtirish mumkin, lekin bu vaqt oladi.
>
> ⚠️ Kalitni **git'ga qo'shmang**. `android/.gitignore` da quyidagilar borligini tekshiring:
> ```
> key.properties
> **/*.keystore
> **/*.jks
> ```

- [x] Kalit yaratildi va zaxiralandi

---

## 6. `android/key.properties`

`android/key.properties` (commit qilinmaydi):

```properties
storePassword=<kalit paroli>
keyPassword=<kalit paroli>
keyAlias=upload
storeFile=<kalitga to'liq yo'l, masalan /Users/ism/keys/ilova-upload.jks>
```

- `keyPassword` — keytool alohida so'ramagan bo'lsa, `storePassword` bilan bir xil;
- `storeFile` — to'liq yo'l eng ishonchlisi. Kalitni `android/app/` ga qo'ysangiz,
  shunchaki fayl nomi (`ilova-upload.jks`) yetadi.

- [x] `key.properties` yaratildi

---

## 7. Gradle'da release imzosini ulash

### `build.gradle.kts` (Kotlin DSL — yangi loyihalar)

**7.1.** Faylning **eng birinchi** qatorlariga (`plugins { }` dan ham oldin):

```kotlin
import java.util.Properties
import java.io.FileInputStream
```

**7.2.** `plugins { ... }` dan keyin, `android { ... }` dan oldin:

```kotlin
// key.properties bo'lmasa (boshqa dasturchi, CI) debug build'lar ishlayveradi
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
```

> Ba'zi maqolalardagi `it.split("=")` usulini ishlatmang — parolda `=` bo'lsa buziladi.

**7.3.** `android { ... }` ichida, `defaultConfig { }` dan keyin:

```kotlin
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            // Mavjud proguardFiles(...) / isMinifyEnabled qatorlari bo'lsa — qoldiring
        }
    }
```

Shablondagi `signingConfig = signingConfigs.getByName("debug")` qatori
**albatta** `"release"` ga almashishi kerak — debug kalit bilan Play qabul qilmaydi.

### `build.gradle` (Groovy — eski loyihalar)

```groovy
def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {
    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
            storePassword keystoreProperties['storePassword']
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.release
        }
    }
}
```

- [x] Imzo sozlandi

---

## 8. Kod qisqartirish (R8) — ehtiyot bo'ling

Release'da Flutter R8 (minify) ni yoqadi. Ba'zi paketlar (ML Kit, Firebase,
to'lov SDK'lari, reflection ishlatadiganlar) release'da `ClassNotFoundException`
yoki "Missing classes" xatosi beradi.

Shunday bo'lsa:
- paket README'sidagi ProGuard qoidalarini `android/app/proguard-rules.pro` ga qo'shing;
- build xatosi `missing_rules.txt` faylini ko'rsatsa — undagi qatorlarni
  `proguard-rules.pro` ga ko'chiring;
- `buildTypes.release` da fayl ulanganini tekshiring:
  ```kotlin
  proguardFiles(
      getDefaultProguardFile("proguard-android-optimize.txt"),
      "proguard-rules.pro",
  )
  ```

Vaqtincha o'chirish (APK kattalashadi): `isMinifyEnabled = false`, `isShrinkResources = false`.

- [x] Release build R8 bilan yig'iladi

---

## 9. Versiya

`pubspec.yaml`:

```yaml
version: 1.0.0+1   # versionName + versionCode
```

- `+` dan keyingi **versionCode** har yuklashda **oshishi shart** — Play bir xil
  raqamni ikkinchi marta qabul qilmaydi;
- `1.0.0` — foydalanuvchiga ko'rinadigan versiya.

- [x] Versiya o'rnatildi

---

## 10. AAB yig'ish va tekshirish

```bash
flutter clean
flutter pub get
flutter build appbundle --release
```

Natija: `build/app/outputs/bundle/release/app-release.aab`

Imzoni tekshirish (`upload` kaliti ko'rinishi kerak, `Android Debug` emas):

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

**Yuklashdan oldin release'ni telefonda sinang** — ruxsat va R8 xatolari faqat
release'da chiqadi:

```bash
flutter build apk --release
flutter install --release -d <qurilma-id>    # qurilmalar: flutter devices
```

Tez-tez uchraydigan xatolar:

| Xato | Yechim |
|---|---|
| Release'da internet ishlamaydi | 3-qadam: `INTERNET` `src/main` da |
| `Failed to exec spawn helper` (Android Studio yangilangandan keyin) | `cd android && ./gradlew --stop` |
| `Keystore file not found` | `key.properties` dagi `storeFile` yo'lini tekshiring |
| `Missing classes detected while running R8` | 8-qadam |
| Play: "signed in debug mode" | 7-qadam: `signingConfig` `"release"` emas |
| Play: "Version code already used" | 9-qadam: `+N` ni oshiring |

- [x] AAB yig'ildi, imzo `upload`, telefonda sinaldi

---

## 11. Play Console

Dasturchi akkaunti: [play.google.com/console](https://play.google.com/console)
(bir martalik to'lov $25). Shaxsiy akkauntlarda birinchi chiqishdan oldin
**yopiq test** talab qilinishi mumkin (12+ tester, 14 kun) — tashkilot akkauntida yo'q.

### 11.1. Ilova yaratish
**Create app** → nom, standart til, "App", "Free / Paid".

### 11.2. Play App Signing
Birinchi AAB yuklanganda taklif qilinadi — **yoqing**. Google ilovani o'z kaliti
bilan imzolaydi, sizniki (5-qadam) faqat yuklash uchun.

### 11.3. Majburiy bo'limlar ("Set up your app")

| Bo'lim | Nima kerak |
|---|---|
| **Privacy policy** | Ochiq URL. Ilova qanday ma'lumot yig'ishi, nima uchun, qancha saqlanishi, qanday o'chirilishi yoziladi. |
| **App access** | Ilova login talab qilsa — Google tekshiruvchilari uchun test login/parol. |
| **Ads** | Reklama bormi. |
| **Content rating** | So'rovnoma (IARC). |
| **Target audience** | Yosh guruhi. Bolalarga mo'ljallangan bo'lsa — qo'shimcha talablar. |
| **Data safety** | Yig'iladigan ma'lumotlar (ism, telefon, joylashuv, suratlar, qurilma ID...), shifrlanadimi, uchinchi tomonga beriladimi. |
| **Account deletion** | Ilovada ro'yxatdan o'tish bo'lsa — hisobni o'chirish yo'li (ilovada va veb-havola). |
| **Financial features / Health / Government** | Shu sohaga tegishli bo'lsa — mos bandlar. |

### 11.4. Do'kon sahifasi (Main store listing)

Hamma rasm va matn **12-qadamda** Kadr Studio bilan tayyorlanadi, bu yerga faqat yuklanadi:

| Play Console maydoni | Fayl (12-qadamdan) | Talab |
|---|---|---|
| App name | `listing.md` → Play · nom | ≤ 30 belgi |
| Short description | `listing.md` → Play · qisqa tavsif | ≤ 80 belgi |
| Full description | `listing.md` → Play · to'liq tavsif | ≤ 4000 belgi |
| App icon | `store/icon-play-512.png` | 512×512 PNG/JPEG, ≤ 1 MB |
| Feature graphic | `store/feature-graphic-1024x500.png` | 1024×500 PNG/JPEG, ≤ 15 MB |
| Phone screenshots | `android/01.png …` | 2–8 ta; tavsiyalarda chiqish uchun ≥ 4 ta 1080×1920 |
| Tablet screenshots | — | faqat planshetni qo'llab-quvvatlasangiz (11.5) |

Har til (uz/ru/en) uchun matnlar alohida: **Main store listing → Manage translations**.

### 11.5. Planshetlar
Ilova planshetga moslanmagan bo'lsa — **Release → Device catalog** da
planshetlarni chiqarib tashlash mumkin.

### 11.6. Chiqarish
**Internal testing** → (kerak bo'lsa **Closed testing**) → **Production**.
Birinchi tekshiruv odatda bir necha kundan bir haftagacha.

- [ ] Internal testing
- [ ] Production

---

## 12. Do'kon rasmlari va matnlari — Kadr Studio

Ikkala do'kon uchun ham shu yerda tayyorlanadi. Uch yo'l bor, natijasi bir xil
(sayt va CLI bitta kodda chizadi):

| Yo'l | Kim uchun | Nima kerak |
|---|---|---|
| **Qo'lda (veb)** | hamma | https://kadr-studio.pages.dev — shablon, skrinshot, matn, **"N ta rasmni yuklash"** → ZIP |
| **AI + sayt** | hamma, kod yuklamasdan | Saytda **"AI bilan ishlash"** → promptni nusxalab o'z AI'ingizga (ChatGPT, Claude…) berasiz → AI bergan JSON'ni qo'yasiz → rasmlarni tanlaysiz → **"Loyihani ochish"** |
| **Lokal CLI** | faqat o'zimda (`~/own_projects/kadr-studio`) | Claude hamma narsani o'zi qiladi: spec, render, tekshiruv, fayllarni ilova repo'siga yozish — 12.5 |

Boshqa odamlarga faqat saytni bering: ularga kod yuklash shart emas. CLI va
repo hozircha ochiq emas.

**AI + sayt — qadamlar:**
1. https://kadr-studio.pages.dev → **"AI bilan ishlash"** → **"Promptni nusxalash"**.
2. Promptni AI'ga yuboring, `<<…>>` joylarga ilova haqida yozing (nomi, nima
   qiladi, skrinshot fayllari nomi, do'konlar va tillar).
3. AI bergan JSON'ni oynaga qo'ying — xato bo'lsa darhol ko'rinadi.
4. **"Rasmlarni tanlash"** (yoki iOS va Android fayllari bir xil nomli bo'lsa,
   masalan `ios/home.png` va `android/home.png` — **"Papkani tanlash"**).
5. Do'kon va tilni tanlang → **"Loyihani ochish"**. Sayt tekshiradi: sarlavha
   2 qatordan oshmaydi, matn qurilmaga tegmaydi, fonda ko'rinadi. Muammo bo'lsa
   ro'yxat chiqadi — AI'dan spec'ni tuzatishni so'rang yoki muharrirda o'zingiz tuzating.
6. **"N ta rasmni yuklash"** → ZIP. Har do'kon va til uchun 5–6-qadam qaytariladi.
   Feature graphic va ikonkalar oynadagi alohida tugmalar bilan yuklanadi.

### 12.1. Ilovaning haqiqiy ekranlarini olish

Do'kon rasmidagi ekran — ilovaning **haqiqiy** ekrani bo'lishi kerak (Apple va
Google ikkalasi ham yo'q funksiyani ko'rsatgan rasmni rad etadi). Har platformadan
alohida oling: iOS status bari Android rasmida bo'lmasin.

```bash
# iOS — iPhone 17 simulyatori (1206×2622)
open -a Simulator && flutter run -d <iphone-sim-id>
xcrun simctl status_bar booted override --time 9:41 --batteryLevel 100 --cellularBars 4
xcrun simctl io booted screenshot shots/ios/01-home.png

# iPad (ilova iPad'da ishlasa) — iPad Pro 13" simulyatori
xcrun simctl io booted screenshot shots/ipad/01-home.png

# Android — emulyator yoki USB orqali telefon
adb shell settings put global sysui_demo_allowed 1
adb exec-out screencap -p > shots/android/01-home.png
```

Ekranda shaxsiy ma'lumot (haqiqiy telefon raqami, ism, token) bo'lmasin — demo
akkaunt bilan oling. 4–6 ta eng muhim ekran yetarli: birinchi 2–3 tasini
foydalanuvchi ko'proq ko'radi.

### 12.2. Qaysi qurilmaga qanday rasm

| Qurilma | Kadr Studio target | O'lcham | Soni | Qachon kerak |
|---|---|---|---|---|
| **iPhone** | `iphone` | 1179×2556 | 1–10 | **har doim** (App Store'ning majburiy guruhi) |
| iPhone katta | `iphone-6.9` | 1320×2868 | 1–10 | App Store Connect so'rasa |
| **iPad** | `ipad` | 2064×2752 | 1–10 | ilova iPad'da ishlasa (Flutter'da odatda ishlaydi!) |
| iPhone Duo | veb muharrir, "iPhone Duo" | 1398×2034 / 2007×2853 | 1–10 | 2027-apreldan iOS 27.1 SDK bilan yig'ilgan ilovalarga |
| **Android telefon** | `android` | 1080×1920 | 2–8 | **har doim** |
| Android planshet | `android` + `"orientation"` | — | — | planshetni qo'llab-quvvatlasangiz |

Muhim farqlar:
- **Android rasmida iPhone ramkasi bo'lmaydi.** Kadr Studio Android uchun ramkasiz
  umumiy qurilma chizadi (Google Play qurilma tasvirini tavsiya qilmaydi).
- **iPad rasmi — iPad'dagi haqiqiy ekran.** Telefon ekranini iPad ramkasiga
  qo'yish rad etilishga olib keladi; ilova iPad'da telefon kengligidagi ustun
  bo'lib ko'rinsa, Apple 4-qoida (Design) bo'yicha qaytaradi.
- **PNG'da shaffoflik (alpha) bo'lmasin** — ikkala do'kon ham rad etadi.
  Kadr Studio buni avtomatik tekshiradi.
- Apple bitta katta o'lchamni oladi va kichik iPhone'larga o'zi kichraytiradi.

### 12.3. Ikonka va feature graphic

| Fayl | Qayerga | Talab |
|---|---|---|
| `store/icon-play-512.png` | Play Console → App icon | 512×512, ≤ 1 MB |
| `store/icon-appstore-1024.png` | Xcode'dagi AppIcon (4-qadam) allaqachon yuboradi; tekshirish uchun | 1024×1024, alpha yo'q |
| `store/feature-graphic-1024x500.png` | Play Console → Feature graphic | 1024×500, ≤ 15 MB |

- Ikonka manbasi — ilovaning o'z ikonkasi:
  `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png`.
  Kadr Studio uni chizmaydi, faqat do'kon o'lchamiga keltiradi.
- Ikonka **to'liq kvadrat** bo'lsin: burchaklarni do'kon o'zi yumaloqlaydi.
  Rasm ichida yana yumaloq kvadrat va soya chizilgan bo'lsa, do'konda "ikonka
  ichida ikonka" bo'lib ko'rinadi.
- Feature graphic: chapda qisqa shior (2 qator), o'ngda ilova ekrani. Mayda matn
  yozmang — u kichik kartada ham ko'rinadi.

### 12.4. Matnlar

| Do'kon | Maydon | Chegara |
|---|---|---|
| Google Play | Nom | 30 belgi |
| | Qisqa tavsif | 80 belgi |
| | To'liq tavsif | 4000 belgi |
| App Store | Name | 30 belgi |
| | Subtitle | 30 belgi |
| | Promotional text (review'siz o'zgartiriladi) | 170 belgi |
| | Description | 4000 belgi |
| | Keywords (vergul bilan, probelsiz) | 100 **bayt** |

Qoidalar (ikkala do'kon):
- ilovada **yo'q** funksiyani yozmang; "№1", "eng yaxshi", "bepul" (pullik qism
  bo'lsa), narx va chegirma, boshqa ilova/brend nomlarini yozmang;
- qisqa tavsif / subtitle — ilova **nima qilishi**, reklama shiori emas;
- to'liq tavsif: 1 gapda nima → 3–6 asosiy imkoniyat ro'yxat bilan → kimga mos →
  aloqa. Emoji kam, BOSH HARF bilan yozmang;
- App Store keywords'ga nom va subtitle'dagi so'zlarni takrorlamang (allaqachon hisoblanadi);
- har til (uz/ru/en) uchun alohida yoziladi, mashina tarjimasi tekshiriladi.

Kadr Studio'da `listing` bo'limiga yozilsa, belgi soni tekshirilib `store/listing.md`
chiqadi — undan Play Console / App Store Connect'ga ko'chiriladi.

### 12.5. Lokal CLI — faqat o'zimda

`~/own_projects/kadr-studio` bor kompyuterda Claude butun ishni o'zi qiladi.
Ilova repo'sida (masalan `quizz_up_flutter`) Claude'ga shunday deyiladi:

> "Kadr Studio bilan do'kon skrinshotlarini tayyorla: iPhone va Android, uz va ru.
> Qo'llanma: ~/own_projects/kadr-studio/AGENTS.md"

Claude nima qiladi (qo'lda ham shunday):

```bash
K=~/own_projects/kadr-studio/scripts/cli.mjs
node $K doctor                         # Node, Chromium, shriftlar tayyormi — bo'lmasa tuzatish yo'li
# 1) Ekranlar: Flutter testida (simulyatorsiz) — namuna kadr-studio/examples/flutter/
flutter test --update-goldens test/store_screenshots_test.dart   # → test/store_shots/{ios,android}/*.png
# 2) Spec qoralamasi rasmlardan: platformani o'lchamdan aniqlaydi, sarlavhalar "TODO"
node $K init test/store_shots --out store/kadr.json
# 3) Sarlavhalarni yozish, keyin tekshirish (brauzersiz, <1 soniya)
node $K validate store/kadr.json
# 4) Chizish: rasmlar + preview.png (hammasi bitta rasmda) + tekshiruv
node $K shots store/kadr.json --json
```

Foydali spec maydonlari (to'liq ro'yxat — `kadr-studio/AGENTS.md`):
- `"output": {"android": "../android/fastlane/metadata/android/{locale}/images/phoneScreenshots"}`
  va `"fileName": "{nn}_{target}"` — rasmlar to'g'ridan-to'g'ri ilova repo'siga yoziladi;
- `"statusBar": "auto"` — Flutter testida chizilgan ekranlarga status bar;
- `"theme": {"font": "Poppins", "fontFiles": {"700": "../assets/fonts/Poppins/Poppins-Bold.ttf"}}` — ilovaning o'z shrifti;
- `"icon"`, `"featureGraphic"`, `"listing"` — `store/` papkasiga ikonka, feature graphic va `listing.md`.

Xato bo'lsa buyruq exit 1 bilan to'xtaydi va nimani o'zgartirish kerakligini
aytadi. Ilova repo'siga spec va skrinshotlar commit qilinadi; `out/` va
`*.kadr.json` (ichida rasmlar, har biri bir necha MB) — yo'q: `.gitignore` ga qo'shing
yoki `--no-project` bilan yozdirmang. Layout boshqa o'lchamda (Android, iPad) matnni yopadigan bo'lsa, qurilma
avtomatik suriladi. Natijani qo'lda tuzatish: saytda **Loyihalarim → Fayldan
ochish** → `out/<name>/<target>.kadr.json`.

- [ ] Skrinshotlar: iPhone, (iPad), Android
- [x] Ikonka 512 va feature graphic
- [x] Matnlar uz/ru/en, chegaradan oshmagan

---

## 13. App Store'ga chiqarish

Mac va Xcode kerak. Dasturchi akkaunti:
[developer.apple.com](https://developer.apple.com/programs/) — yiliga $99.

### 13.1. Bundle ID va imzo

- Xcode → `ios/Runner.xcworkspace` → Runner → **Signing & Capabilities**:
  Team tanlang, "Automatically manage signing" yoqilgan.
- Bundle Identifier — 2-qadamdagi bilan bir xil (`uz.kompaniya.ilova`).
- Ilova ishlatadigan imkoniyatlar (Push Notifications, Sign in with Apple,
  Associated Domains) shu yerda qo'shiladi.

### 13.2. Ruxsat matnlari (`ios/Runner/Info.plist`)

Kamera, galereya, joylashuv, mikrofon ishlatilsa — har biriga **aniq sabab** matni.
Bo'lmasa ilova o'sha joyda yopiladi, Apple rad etadi:

```xml
<key>NSCameraUsageDescription</key>
<string>Profil rasmini olish uchun kamera kerak.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Profil rasmini galereyadan tanlash uchun.</string>
<key>ITSAppUsesNonExemptEncryption</key>
<false/>   <!-- faqat HTTPS ishlatilsa; har yuklashdagi eksport savolini yopadi -->
```

### 13.3. Ko'p uchraydigan rad etishlar

| Qoida | Nima | Yechim |
|---|---|---|
| 4.8 Login Services | Google/Facebook bilan kirish bor, Apple yo'q | **Sign in with Apple** qo'shing (Firebase'da Apple provayder ham) |
| 5.1.1(v) | Ro'yxatdan o'tish bor, o'chirish yo'q | Ilova ichida "Hisobni o'chirish" |
| 4 Design | iPad'da telefon kengligidagi ustun | Ilovani iPad'ga moslang yoki iPad'ni o'chiring (Xcode → Supported Destinations) |
| 2.1 App Completeness | Tugma ishlamaydi, crash | iPad simulyatorida ham to'liq sinang |
| 2.3 Metadata | Skrinshot ilovaga mos emas | 12.1: faqat haqiqiy ekranlar |

### 13.4. Build va yuklash

```bash
flutter clean && flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release
```

Natija: `build/ios/ipa/*.ipa`. Yuklash: **Transporter** ilovasi (Mac App Store)
yoki Xcode → Product → Archive → Distribute App. Build raqami (`pubspec.yaml`
dagi `+N`) har yuklashda oshadi.

### 13.5. App Store Connect

[appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Apps → +** → New App
(nom, til, bundle ID, SKU). Keyin:

| Bo'lim | Nima kerak |
|---|---|
| **App Information** | Kategoriya, Content rights, Age rating so'rovnomasi |
| **Pricing and Availability** | Narx, davlatlar |
| **App Privacy** | Privacy policy URL va yig'iladigan ma'lumotlar (11.3 dagi Data safety bilan bir xil) |
| **Version → Screenshots** | 12-qadam: iPhone (majburiy), iPad (iPad'da ishlasa) |
| **Version → matnlar** | `listing.md` → App Store: subtitle, promo, description, keywords, support URL |
| **App Review Information** | Demo login/parol, aloqa, izoh (ilova nima qilishi) |
| **Build** | TestFlight'dan yuklangan build tanlanadi |

### 13.6. Chiqarish
**TestFlight** (ichki testerlar) → **Add for Review** → **Submit**. Birinchi
tekshiruv odatda 1–3 kun. Rad etilsa — Resolution Center'da javob yoziladi,
tuzatilgan build raqami bilan qayta yuboriladi.

- [ ] TestFlight
- [ ] Review'ga yuborildi
- [ ] Chiqdi

---

## Har keyingi yangilanishda

1. `pubspec.yaml` da versionCode (`+N`) ni oshirish.
2. `flutter build appbundle --release`.
3. Release'ni telefonda sinash.
4. Play Console → yangi release → AAB → "Release notes" (har til uchun).
5. iOS: `flutter build ipa --release` → Transporter → App Store Connect → yangi versiya → "What's New".
6. Ekranlar o'zgargan bo'lsa — 12-qadam: Kadr Studio'da spec'ni qayta ishga tushirish.
