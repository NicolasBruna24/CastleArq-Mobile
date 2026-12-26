# CastleArq Mobile

> **Experimental / pre-alpha.** M0 and M1 are closed. Local workstation
> connectivity is in progress through [M2-03](docs/reports/M2-03.md).

CastleArq Mobile is the mobile client of the CastleArq ecosystem. Its
goal is to let a user reach personal AI infrastructure that runs on
their own workstation, rather than executing inference on the phone.

The ecosystem is Intel-first, but this app does **not** require Intel
hardware, and it does **not** currently run real inference. The chat
simulates replies locally. Network traffic is limited to pairing and
checking a workstation on a private LAN.

**Status:** experimental / pre-alpha. The repository is being prepared
for its first public release as an open-source experimental project.
Until the repository is created, no public links to it are included
here.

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

## Relationship with the rest of CastleArq

- **CastleArq Core** — the workstation-side service where inference
  would run in future phases. Not connected yet.
- **CastleArq Desktop** — the desktop client of the ecosystem. This
  repository is independent of it.
- **CastleArq Mobile** (this repository) — the Android client. In M1
  it only simulates the chat experience locally.

## Current status (M0 + M1 closed)

- **M0 — Foundation & Environment Discovery:** closed 2026-12-22.
- **M1 — Chat Experience:** closed 2026-12-24. Validated on a
  physical Android device (Xiaomi 23090RA98G, Android 16 / API 36).
  One documented exception: physical error/retry testing was not
  executable with the current build (the mock provider never fails
  by default), so that behaviour is covered only by automated tests.
  See `docs/reports/M1-CLOSE.md`.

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

## What is planned (not implemented)

Future phases are provisional and require explicit authorisation
before starting. See `docs/PUBLIC-ROADMAP.md` and
`docs/roadmap/ROADMAP.md`:

- M2-04 — Physical validation of local workstation connectivity
- M3 — Streaming & cancellation
- M4 — Conversation persistence
- M5 — CastleArq Core integration
- M6 — Authentication & device pairing
- M7 — Secure remote access
- M8 — Multimodal input
- M9 — Workstation power management
- M10 — Agents & tools
- M11 — Multimedia generation
- M12 — Personal memory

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

Thin client: inference belongs on the workstation, never on the
phone. Chat state stays in memory. The inference provider is injected,
so a future real provider can replace the mock without touching the
domain or presentation. Details: `docs/architecture/OVERVIEW.md`
and `docs/architecture/M1-CHAT-ARCHITECTURE.md`.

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

- Demonstration only: replies are fixed simulated texts, not model
  output.
- One local link at a time. Physical validation of the M2 APK is pending.
- Themes are not saved across restarts.
- Only Android is present in this repository; other platforms are
  not claimed.
- Compatibility has only been physically validated on one device
  (Android 16 / API 36); no broader compatibility is claimed.
- Screenshots in this repository are real captures from one
  validated device; they show only the local demonstration mode.

## License

Licensed under the Apache License, Version 2.0. See `LICENSE` for
the full text. Third-party dependencies keep their own licences
(BSD-3-Clause and Apache 2.0); see `docs/reports/PUBLISHING-AUDIT.md`
for the inventory.

## Contributing

See `CONTRIBUTING.md`. Security reports: see `SECURITY.md`.

Spanish version: `README.es.md`.
