# Release checklist

Everything needed to put Torex AI on the App Store and Google Play, in order.

---

## 1. Android signing — done

A 4096-bit RSA key was generated and the build is wired to it.

| Item | Value |
| --- | --- |
| Keystore | `android/keystore/torex-release.jks` (PKCS12) |
| Alias | `torex` |
| Valid until | 2054-04-18 |
| SHA-256 | `93:F2:26:29:1D:44:8B:A6:2E:BA:A7:8A:E3:F3:48:DF:5E:6A:9E:97:BE:16:71:1F:F7:2F:9F:1A:4C:91:60:E2` |
| Config | `android/key.properties` |

**Both files are committed on purpose.** This project is published openly and
the signing material ships with the repository so a clone can produce a release
build immediately, with no extra setup.

Two consequences worth stating plainly:

- Anyone who clones the repository can sign a build that Play treats as the same
  app. That is acceptable for a public, self-published project; it is not
  acceptable if the app later moves to an organisation account.
- If you fork this project and publish under your own developer account, run
  `keytool -genkeypair` with your own details and replace the keystore. Reusing
  this one would tie your listing to a key anyone can read.

Keep a copy of the keystore outside the repository as well. Play can still
recover if you lose it **and** have enrolled in Play App Signing; otherwise the
app cannot be updated under the same identity.

Verify at any time:

```bash
cd android && ./gradlew signingReport
```

Build a Play-ready bundle:

```bash
flutter build appbundle --release
# build/app/outputs/bundle/release/app-release.aab
```

**Enable Play App Signing** when you create the Play listing. Google then holds
the real signing key and the upload key above only authorises uploads — losing
it becomes recoverable.

---

## 2. iOS signing — needs your Apple account

The Xcode project already carries the team `Z93FJSJQWX` and the bundle id
`torexdev.uz.torexAi`. Verify the bundle id in App Store Connect matches, or
change it in Xcode → Runner → Signing & Capabilities.

```bash
open ios/Runner.xcworkspace
```

1. Select the Runner target → **Signing & Capabilities**.
2. Confirm **Automatically manage signing** and your team.
3. Archive: **Product → Archive** → **Distribute App → App Store Connect**.
4. Or from the CLI once signing works:
   ```bash
   flutter build ipa --release
   ```

`flutter build ipa --release --no-codesign` already succeeds, so the project
itself is release-clean.

---

## 3. Versioning

`pubspec.yaml` is the single source of truth:

```yaml
version: 1.1.0+2   # name+code
```

`flutter build` maps it to `CFBundleShortVersionString` / `versionName` and
`CFBundleVersion` / `versionCode`. Bump the build number for every upload.

---

## 4. Store assets — generated

Screenshots are rendered by the app itself at exact store pixel sizes, so they
can never drift from the real UI.

| Target | Size | Files |
| --- | --- | --- |
| App Store 6.7" | 1290×2796 | `store/ios_6.7/01…05.png` |
| App Store 6.5" | 1242×2688 | `store/ios_6.5/01…05.png` |
| Play phone | 1080×1920 | `store/play/<til>/android/01…04.png` (Kadr Studio) |

Regenerate after UI changes:

```bash
flutter test test/store_screenshots_test.dart
```

Still to supply manually (neither can be automated sensibly):

- **App icon 1024×1024** — already at
  `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png`
- **Play feature graphic 1024×500** — design a wide crop of the icon and name
- **Play icon 512×512** — downscale the 1024 icon

Copy for both listings, including character counts and review notes:
[`STORE_LISTING.md`](STORE_LISTING.md).

---

## 5. Forms

### App Store Connect

| Field | Value |
| --- | --- |
| Privacy Policy URL | `https://github.com/To-Rex/torex-ai/blob/main/docs/PRIVACY.md` |
| Support URL | same, or a dedicated support page |
| Age rating | **17+** |
| Contains user-generated content | **Yes** |
| Contains AI-generated content | **Yes** |
| App Privacy | **Data Not Collected** |
| In-app purchases | None |

### Google Play Console

| Field | Value |
| --- | --- |
| Data safety | No data collected or shared |
| Content rating | **18+** (AI-generated content) |
| Ads | No |
| In-app purchases | No |
| Target audience | 18+ |

Full answers with rationale: [`STORE_LISTING.md`](STORE_LISTING.md).

---

## 6. Review readiness

Confirmed in the build:

- [x] Every AI answer has a **flag** action → report sheet with six reasons
- [x] Reports are stored locally and can be sent to the support mailbox
- [x] AI disclaimer before the first conversation
- [x] Privacy policy inside the app
- [x] `PrivacyInfo.xcprivacy` present in the bundle, tracking `false`
- [x] Real support mailboxes (no placeholder)
- [x] "Not affiliated with…" trademark note in About and in the policy
- [x] No login, so no account-deletion flow is required
- [x] No analytics, so Data Safety / App Privacy are simple and honest
- [x] Demo Deploy key so a reviewer can try it without credentials

---

## 7. Google's closed test gate

A **new personal** Play developer account must run a closed test with **12
testers for 14 continuous days** before production can be requested. Plan a
month.

Practical setup:

1. Create the app, upload the first AAB to **Internal testing**, then promote
   the same build to **Closed testing**.
2. Add 12 testers by email list, or use a Google Group.
3. Ask them to install, open, and accept the AI notice — a launch counts, but
   ask for at least one real conversation each.
4. After 14 days, apply for production access and describe what you learned.

---

## 8. Shipping the demo key

The demo key is deliberately not in git (this repository is public).

```bash
flutter build appbundle --release \
  --dart-define=DEPLOY_DEMO_KEY="<the shared key>"

flutter build ipa --release \
  --dart-define=DEPLOY_DEMO_KEY="<the shared key>"
```

Or, for repeated local builds:

```bash
cp .env.demo.example .env.demo   # fill in the key
./tool/prepare_demo_key.sh
```

Rotate the key if it is abused: replace the `--dart-define` value and ship an
update.
