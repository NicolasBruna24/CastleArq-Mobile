# CastleArq Mobile

> **Experimental / pre-alpha.** [M3 closed](docs/reports/M3-CLOSE.md)
> on 27 December 2026. A physical Android 16 phone (API 36) completed
> a real conversation over Wi-Fi on a private LAN.

CastleArq Mobile is the Android client for CastleArq. It starts in
**Demostración local**, with simulated replies on your phone. If you
choose **Chat real**, Mobile sends each message to CastleArq Core over
LAN v2. The model runs on the workstation and keeps context for the
life of the session. A compatible public Core distribution is pending.

The ecosystem prioritises Intel. Mobile requires no Intel hardware.

## Screenshots

The third turn in M3 went from provisional to confirmed. The second
screenshot already shows the token limit set for the next test.

<p align="center">
  <img src="docs/reports/M3-03/turno-provisional.png" width="220" alt="Real chat showing a pending message and the provisional reply as text arrives">
  <img src="docs/reports/M3-03/turno-confirmado.png" width="220" alt="Reply confirmed by Core and three completed turns">
</p>

These earlier M1 screenshots show **local demonstration** and appearance
on the same phone.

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

1. With the phone and workstation on the same private Wi-Fi network,
   open **Workstation**. Ask the owner for a single-use LAN v2 invitation.
   LAN v1 supports only pairing, authentication, status and permission
   checks. Switching to v2 requires unlinking and pairing again.
2. Tap **Conectar una workstation** and scan the QR code. Check the IP,
   port and full SHA-256 CA fingerprint against the Core console.
3. Before approval, compare the eight-digit code, the CA fingerprint and,
   for v2, the phone's public key fingerprint on both screens.
   Cancel on any mismatch.
4. New devices have no permissions. The owner grants `status.read` and
   `capabilities.read` for basic checks. For chat, the owner must also
   grant inference permissions, enable inference and publish an admitted
   model for your phone. Tap **Actualizar estado**.

Mobile talks directly to Core. CastleArq Desktop is a separate client.
**Desvincular** deletes the local credential. The owner must remove the
device in Core to revoke access.

## Chatting with a model

In **Modo de chat**, choose **Chat real**. Review the published model's
limits and tap **Abrir sesión**. Once ready, you can adjust the maximum
tokens per reply. Text appears as it arrives. A turn enters the
conversation only after confirmation.

Tap **Detener** to cancel. If cancellation is pending, tap
**Comprobar estado**. After a Wi-Fi interruption, reconnect and check the session
before sending another message. Mobile never resends a message automatically
or reconstructs a missing reply. Use **Cerrar sesión** to release the
engine before switching models or returning to the demo. If closure
remains unconfirmed, check the engine in Core.

## Closed milestones

- M0 established the project foundation on 2026-12-22.
- [M1](docs/reports/M1-CLOSE.md) validated local chat on 2026-12-24.
  Automated tests cover chat errors and retry.
- [M2](docs/reports/M2-04.md) validated pairing with Core 0.11.0 on a
  physical Android 16 phone, including recovery after restarts, Wi-Fi
  loss and device revocation.
- [M3](docs/reports/M3-CLOSE.md) validated three turns in one session,
  incremental replies, cancellation, Wi-Fi recovery and engine release.

## What is implemented

- A demo with simulated Spanish replies and a typing indicator.
  A remote error never triggers a simulated reply.
- QR pairing with LAN v1 and v2 over TLS 1.3. Each v2 registration uses
  an individual Android Keystore key and a client certificate for
  mutual TLS 1.3 from activation onwards.
- Authorised Core model catalogue, sessions, streaming replies,
  cancellation and recovery from interruptions.
- Secondary Workstation screen and Appearance screen.
- Appearance themes: System / Light / Dark, kept **in memory only**
  (resetting the app returns to System).
- Responsive layouts validated at 320×568 and 412×915, including
  text scaling up to 2.0 in automated tests.
- Separate in-memory conversations for the two modes.

## Future work

Persistent history is pending. See the [public roadmap](docs/PUBLIC-ROADMAP.md)
and [phase plan](docs/roadmap/ROADMAP.md).

## Architecture

Feature-first Flutter layout:

```text
lib/
  main.dart                            Entry point
  src/app.dart                         MaterialApp, owns ThemeController
  src/features/chat/                   Domain, controller, chat providers, UI
  src/features/home/                   Workstation screen + status
  src/features/settings/               Theme controller + appearance screen
  src/features/workstation/            Pairing, LAN connection and access checks
test/                                  Flutter and host JVM tests
```

`ChatController` uses `MockInferenceProvider` for the demo and
`PairingController.remote` for real chat. See the
[architecture overview](docs/architecture/OVERVIEW.md).

## Requirements and build

- Android 10 (API 29) is the declared minimum. QR pairing uses the rear camera.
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
- The [tested profile](docs/reports/M3-03.md) used Android 16, Core 0.11.0,
  Intel Arc Pro B70, Qwen 3.8 27B Q4_K_M, llama.cpp build 10666,
  Vulkan and a 16,384-token context. Only profiles admitted by Core
  are available. API 29 and other configurations remain unverified.
- Sessions took about 38 s to open. The first fragment arrived about
  34 s after sending a message. The cause of this latency remains unmeasured.
- Renewing access invalidates previous sessions. Themes and conversations
  are lost on restart.
- Internet access to the workstation and remote power controls are
  unavailable. Google Play publication is pending. See the
  [security policy](SECURITY.md).

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).
Third-party dependencies retain their licences. [M3-01](docs/reports/M3-01.md)
covers Bouncy Castle and its MIT notice.

## Contributing

See `CONTRIBUTING.md`. Security reports: see `SECURITY.md`.

Spanish version: `README.es.md`.
