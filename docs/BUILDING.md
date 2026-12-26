# Building CastleArq Mobile

## Requirements

| Requirement | Version |
|---|---|
| Flutter (stable channel) | `>=3.50.3` (verified: 3.50.3) |
| Dart | `^3.14.3` (verified: 3.14.3) |
| JDK | 17 |
| Device | Android 10 (API 29) or newer for platform TLS 1.3 and ALPN |
| Android SDK | with `platform-tools` (ADB); `ANDROID_HOME` / `ANDROID_SDK_ROOT` set |

Only Android is supported by this repository. The app builds a debug
APK; no release signing configuration is present.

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
inventory. After building the APK, run the optional host tests with
`bash test/native/test_pairing.sh` and `python3 -u test/native/test_lan_tls.py`.
They require a JDK, the Gradle cache from the build and Python with
`cryptography`. TLS tests listen on loopback only.

## Physical-device validation

Install the debug APK with ADB (`adb install -r
build/app/outputs/flutter-apk/app-debug.apk`) and verify the initial
disconnected state, the simulated chat, and the appearance screen.
Record device model and Android version with any validation report;
do not publish local SDK paths.
