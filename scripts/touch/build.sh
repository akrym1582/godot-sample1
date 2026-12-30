#!/usr/bin/env bash
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
tools="$ANDROID_HOME/build-tools/36.1.0"
api="$ANDROID_HOME/platforms/android-36/android.jar"
cd "$(mktemp -d "$RUNNER_TEMP/two-finger.XXXXXX")"
mkdir classes
javac --release 11 -cp "$api" -d classes "$src/TwoFingers.java"
"$tools/d8" --lib "$api" --min-api 26 classes/org/islandlife/touchtest/TwoFingers.class
"$tools/aapt" package -M "$src/AndroidManifest.xml" -I "$api" -F test.apk
"$tools/aapt" add test.apk classes.dex
# Unrelated disposable test identity, never used for the game.
export TEST_PASS="$(openssl rand -hex 16)"
keytool -genkeypair -keystore test.p12 -storepass:env TEST_PASS -alias test \
  -keyalg RSA -validity 2 -dname CN=GestureTest
"$tools/apksigner" sign --ks test.p12 --ks-pass env:TEST_PASS --out "$RUNNER_TEMP/touch-test.apk" test.apk
