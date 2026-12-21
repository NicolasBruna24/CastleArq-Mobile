#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: flutter no esta en PATH. Instala Flutter (ver docs/reports/M0-FOUNDATION.md) y reintenta." >&2
  exit 1
fi

flutter doctor -v

flutter pub get
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug

echo "Bootstrap M0 completado. APK: build/app/outputs/flutter-apk/app-debug.apk"
