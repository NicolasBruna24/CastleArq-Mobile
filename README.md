# CastleArq Mobile

> **Experimental / pre-alpha.** [M2 closed](docs/reports/M2-CLOSE.md)
> on 26 December 2026. A physical Android 16 phone connected securely
> to CastleArq Core over Wi-Fi using TLS 1.3.

CastleArq Mobile is the Android client for CastleArq. On a private LAN
you can pair a workstation, check its availability and see the permissions
granted to your phone. **Chat remains a local demonstration** even when
connected. Messages stay on your phone. Remote inference and access
over the Internet are unavailable.

The ecosystem prioritises Intel. Mobile requires no Intel hardware.

## Screenshots

M1 screenshots from the validated physical device (Xiaomi
23090RA98G, Android 16 / API 36). All chat replies shown are
**simulated local demonstrations**, not model output.

<p align="center">
  <img src="docs/screenshots/chat-empty.png" width="220" alt="Empty chat in local demonstration mode, workstation disconnected">
  <img src="docs/screenshots/chat-simulated-reply.png" width="220" alt="Chat with a labelled simulated reply">
  <img src="docs/screenshots/chat-light.png" width="220" alt="Chat in light theme">
</p>
<p align="center">
  <img src="docs/screenshots/chat-dark.png" width="220" alt="Chat in dark theme">
  <img src="docs/screenshots/workstation.png" width="220" alt="Workstation screen, disconnected, connect action disabled">
  <img src="docs/screenshots/appearance.png" width="220" alt="Appearance screen with System, Light and Dark themes">
</p>

## Connecting to a workstation

1. On the same local network, open **Workstation** from the chat banner.
   The owner must enable Core LAN v1 and generate a single-use invitation.
2. Tap **Conectar una workstation** and scan the QR code. Check the IP,
   port and full SHA-256 fingerprint against the Core console. Cancel if
   any value differs.
3. Compare the eight-digit code and fingerprint on both screens before
   approving the phone at the workstation. New devices have no permissions.
4. The owner grants `status.read` and `capabilities.read` in Core.
   Tap **Actualizar estado** to check access.

Mobile talks directly to Core. CastleArq Desktop is a separate client.
**Desvincular** deletes the local credential. The owner must remove the
device in Core to revoke access.

## Closed milestones

- M0 established the project foundation on 2026-12-22.
- [M1](docs/reports/M1-CLOSE.md) validated local chat on 2026-12-24.
  Automated tests cover chat errors and retry.
- [M2](docs/reports/M2-04.md) validated pairing with Core 0.11.0 on a
  physical Android 16 phone, including recovery after restarts, Wi-Fi
  loss and device revocation.

## What is implemented

- Chat screen as the home experience, in a clearly labelled local
  demonstration mode: simulated Spanish replies, typing indicator,
  error banner with retry (automated tests only, see above).
- QR pairing with Core LAN v1 over TLS 1.3, a device credential protected
  by Android Keystore, and authenticated status and permission checks.
  Tap the workstation banner to check access or forget the local link.
- Secondary Workstation screen and Appearance screen.
- Appearance themes: System / Light / Dark, kept **in memory only**
  (resetting the app returns to System).
- Responsive layouts validated at 320×568 and 412×915, including
  text scaling up to 2.0 in automated tests.
- Conversations stay in memory. Chat messages never go to Core.

## Future work

M3 awaits explicit authorisation. See the [public roadmap](docs/PUBLIC-ROADMAP.md)
and [phase plan](docs/roadmap/ROADMAP.md).

## Architecture

Feature-first Flutter layout:

```text
lib/
  main.dart                            Entry point
  src/app.dart                         MaterialApp, owns ThemeController
  src/features/chat/                   Domain, controller, mock provider, UI
  src/features/home/                   Workstation screen + status
  src/features/settings/               Theme controller + appearance screen
  src/features/workstation/            Pairing, LAN connection and access checks
test/                                  Flutter and host JVM tests
```

Chat uses `MockInferenceProvider`. A separate pairing controller manages
access to Core. See the [architecture overview](docs/architecture/OVERVIEW.md).

## Requirements and build

- Android 10 (API 29) or newer. QR pairing uses the rear camera.
- Flutter `>=3.50.3` (Dart `^3.14.3`), Android SDK with
  `platform-tools`, JDK 17.
- Verified with Flutter 3.50.3 / Dart 3.14.3.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Or `scripts/bootstrap.sh` (doctor, pub get, format, analyze, test,
debug APK). Full details: `docs/BUILDING.md`.

## Known limitations

- One local link at a time. Status reflects the last authenticated check.
  If Core stops while the network stays up, use **Actualizar estado**.
- Android 10 is the declared minimum. Physical testing covered one
  Android 16 device (API 36).
- Themes and conversations are lost on restart.
- Anyone holding a copy of a valid Bearer token can exercise its permissions.
  See the [security policy](SECURITY.md).

## License

Licensed under the Apache License, Version 2.0. See `LICENSE` for
the full text. Third-party dependencies keep their own licences
(BSD-3-Clause and Apache 2.0); see `docs/reports/PUBLISHING-AUDIT.md`
for the inventory.

## Contributing

See `CONTRIBUTING.md`. Security reports: see `SECURITY.md`.

Spanish version: `README.es.md`.
