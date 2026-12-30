#!/usr/bin/env bash
set -euo pipefail
export PATH="$ANDROID_HOME/platform-tools:$PATH"
for rev in ae7c256eee1eb250b248998d0c591a56b2e5a6ef 3b3ea94d00ffa0cda2dbf9d47ff65496840726d9; do
  git worktree add -q --detach "$RUNNER_TEMP/$rev" "$rev"
  (
    cd "$RUNNER_TEMP/$rev"
    git rev-parse HEAD
    test -z "$(git status --porcelain)"
    godot --headless --import > "$RUNNER_TEMP/import-$rev.log" 2>&1
    apk="$RUNNER_TEMP/${rev:0:7}.apk"
    godot --headless --export-debug "Android CI" "$apk" > "$RUNNER_TEMP/export-$rev.log" 2>&1
    "$ANDROID_HOME/build-tools/36.1.0/apksigner" verify "$apk"
    "$ANDROID_HOME/build-tools/36.1.0/aapt" dump badging "$apk" | grep -E '^(package:|native-code:)'
  )
done
# Same AVD setup and process lifetime, with no artifacts.
sed -n '/^sudo chown/,/^adb install/{ /^adb install/!p; }' scripts/avd.sh > "$RUNNER_TEMP/boot.sh"
source "$RUNNER_TEMP/boot.sh"
pkg=org.islandlife.ci
adb shell wm fixed-to-user-rotation enabled
adb shell wm user-rotation lock 1
adb emu sensor set acceleration 9.78:0.3:0.65
sleep 25
for rev in ae7c256 3b3ea94 3b3ea94 ae7c256;do
  adb install "$RUNNER_TEMP/$rev.apk"
  adb logcat -c
  timeout 170 python3 -u scripts/sweep.py "$rev"
  adb shell am force-stop "$pkg"
  adb uninstall "$pkg"
done
