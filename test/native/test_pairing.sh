#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source_dir=android/app/src/main/java/dev/nicobrunaf/castlearq_mobile
jars=("${GRADLE_USER_HOME:-$HOME/.gradle}"/caches/modules-2/files-2.1/com.google.zxing/core/3.5.4/*/core-3.5.4.jar)
output=build/pairing-probe
mkdir -p "$output"
javac --release 17 -cp "${jars[0]}" -d "$output" "$source_dir"/{CredentialCipher,PairingQr}.java test/native/PairingProbe.java
java -cp "$output:${jars[0]}" dev.nicobrunaf.castlearq_mobile.PairingProbe
