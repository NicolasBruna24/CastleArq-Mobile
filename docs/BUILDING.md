# Building CastleArq Mobile

## Requirements

| Requirement | Version |
|---|---|
| Flutter (stable channel) | `>=3.50.3` (verified: 3.50.3) |
| Dart | `^3.14.3` (verified: 3.14.3) |
| JDK | 17 |
| Device | Android 10 (API 29) or newer for platform TLS 1.3 and ALPN |
| Android SDK | with `platform-tools` (ADB); `ANDROID_HOME` / `ANDROID_SDK_ROOT` set |

Only Android is supported. The debug APK tested in [M3-03](reports/M3-03.md)
declared minSdk 29 and targetSdk 36. Physical validation covered one
Android 16 phone (API 36). Earlier reports that mention minSdk 24 predate
the change in M2-03. API 29 validation is still pending. No release
signing configuration is present.

## Quick start

```sh
flutter doctor -v
flutter pub get
flutter run
```

## Verify

```sh
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

The debug APK is written to:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

`scripts/bootstrap.sh` runs doctor, `pub get`, format check, analyze,
tests, and the debug APK build in one go. Note: the script's final
echo still says "Bootstrap M0 completado" (stale message, cosmetic
only); the commands it runs are current.

## Dependencies

Direct dependencies (`pubspec.yaml`):

- `flutter` (SDK)
- `material_ui: ^1.14.0` — the official Flutter Material Design
  library, used because `package:flutter/material.dart` is
  deprecated in Flutter 3.50.3 (see `docs/architecture/OVERVIEW.md`).
- Dev: `flutter_test` (SDK), `flutter_lints: ^5.0.0`.

`pubspec.lock` is committed. The Android app uses CameraX and ZXing Core
for local QR scanning. See [M2-02](reports/M2-02.md) for the dependency
inventory. Gradle also resolves Bouncy Castle `bcpkix-jdk18on` 1.86 and
its `bcutil` and `bcprov` dependencies at the same version. Mobile uses
them for the [PKCS #10 request](reports/M3-01.md) during LAN v2 pairing.

Optional host tests require a JDK, the populated Gradle cache from the
APK build and Python with `cryptography`. The TLS probes use loopback only.

```sh
bash test/native/test_pairing.sh
python3 -B test/native/test_lan_tls.py
python3 -B test/native/test_client_identity.py
```

## Physical-device validation

With the owner's permission, check the package name and signing certificate
before updating an existing installation. For a single USB phone, use
`adb -d install -r build/app/outputs/flutter-apk/app-debug.apk` to preserve
app data. A fresh installation starts disconnected. An activated link
triggers an authenticated check on launch. Chat starts in local demo mode.

Pairing requires the rear camera, camera permission and a private local
network shared with Core. The debug build and automated tests do not require
a live workstation. LAN v1 covers [connectivity](reports/M2-CLOSE.md) only.
Real chat requires [LAN v2 activation](reports/M3-01-PHYSICAL.md) with an
Android Keystore identity, mutual TLS 1.3, inference permissions and a model
published for the device. Select **Modo de chat** → **Chat real**.

The [physical campaign](reports/M3-03.md) used Core 0.11.0 on a workstation
with Intel Arc Pro B70, Vulkan, llama.cpp build 10666, Qwen 3.8 27B Q4_K_M
and a 16,384-token context. The model runs in Core. This profile describes
one validation run. A compatible public Core distribution and Google Play
publication are pending. Keep invitations, device identifiers, tokens and
personal paths out of reports.
