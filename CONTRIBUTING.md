# Contributing to CastleArq Mobile

CastleArq Mobile is experimental / pre-alpha. M0 through [M3](docs/reports/M3-CLOSE.md)
are closed. M3 covers one physical Android 16 profile. API 29 validation
is pending. Contributions that start a new phase,
add dependencies, or change the architecture need explicit maintainer
approval first — please open an issue to discuss before sending a
large change.

## Ground rules

- No real secrets, credentials, tokens, private endpoints, or local
  absolute paths in code, tests, or documentation.
- Do not present planned features as available. Keep the README,
  `docs/PUBLIC-ROADMAP.md`, and `docs/roadmap/ROADMAP.md` consistent
  with what the code actually does.
- No new dependencies without a concrete, documented justification.
- Keep [LAN v1](docs/reports/M2-CLOSE.md) limited to connectivity.
  Real chat requires explicit selection, an authorised Core model and
  [LAN v2](docs/reports/M3-02.md) with mutual TLS 1.3. Keep device keys
  in Android Keystore and chat history in memory.
- Label simulated replies clearly and keep demo messages on the phone.
  Never substitute a simulation for a failed remote turn.

## Development setup

See `docs/BUILDING.md`. In short: Flutter `>=3.50.3` (Dart
`^3.14.3`), Android SDK with `platform-tools`, JDK 17.

## Before opening a pull request

Run all of these and make sure they pass:

```sh
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

`scripts/bootstrap.sh` runs the same sequence.

## Pull requests

- Branch from `main`; keep changes small and focused on one objective.
- Describe what changed, why, and how it was verified (commands run
  and their real results).
- If a change affects behaviour visible to users, update the README
  and relevant docs in the same pull request.
- Do not include generated artefacts (`build/`, `.dart_tool/`,
  `*.apk`, `android/local.properties`); they are gitignored.

## Reporting issues

Use GitHub Issues once the repository is public. Include the device
model, Android version, Flutter/Dart versions (`flutter doctor -v`),
and steps to reproduce. Do not attach logs containing personal data
or credentials.
