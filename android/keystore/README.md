# Release keystore

`torex-release.jks` is the Android signing key for Torex AI. It is committed on
purpose: this is a public, self-published project and a clone should be able to
build a release bundle without any extra setup.

| Field | Value |
| --- | --- |
| Alias | `torex` |
| Type | PKCS12, RSA 4096 |
| Valid until | 2054-04-18 |
| Password | see `android/key.properties` |
| SHA-256 | `93:F2:26:29:1D:44:8B:A6:2E:BA:A7:8A:E3:F3:48:DF:5E:6A:9E:97:BE:16:71:1F:F7:2F:9F:1A:4C:91:60:E2` |

## If you fork this project

Generate your own key before publishing under a different account:

```bash
keytool -genkeypair -v \
  -keystore android/keystore/torex-release.jks \
  -alias torex -keyalg RSA -keysize 4096 -validity 10000 \
  -storetype PKCS12
```

Then run `./tool/setup_android_signing.sh <password>` to refresh
`android/key.properties`.
