#!/usr/bin/env bash
set -euo pipefail
export PATH="$ANDROID_HOME/platform-tools:$PATH"
for rev in ac3485cc89dd2399b7c037715b1a87682c895815 981a5314a21a8fcac0df9f64f77ff92f9b7f1ccc; do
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
cp scripts/rotate.py "$RUNNER_TEMP/probe.py"
# Keep the original 45s budget, live frames, same-scene checks and capture.
sed -i '/^    s = cold(portrait)/,$d; s/state\["bones"\] != 56/state["bones"] != int(sys.argv[2])/' "$RUNNER_TEMP/probe.py"
cat >> "$RUNNER_TEMP/probe.py" <<'PY'
    s = cold(portrait)
    s = walk_turn(s,landscape)
    s = pause_turn(s,landscape,rapid=True)
    check(shell("pidof",pkg)==pid, "rapid same process "+pid)

run()
PY
failed=0
for rev in ac3485c 981a531 981a531 ac3485c ac3485c 981a531; do
  echo CASE "$rev"
  bones=51
  if [[ $rev == 981a531 ]]; then bones=56; fi
  adb shell wm fixed-to-user-rotation enabled
  adb shell wm user-rotation lock 0
  adb emu sensor set acceleration 0.3:9.78:0.65
  adb install "$RUNNER_TEMP/$rev.apk"
  if python3 -u "$RUNNER_TEMP/probe.py" "$pkg" "$bones"; then
    echo RESULT "$rev" PASS
  else
    echo RESULT "$rev" FAIL
    failed=1
  fi
  adb shell am force-stop "$pkg"
  adb uninstall "$pkg"
done
exit "$failed"
