#!/usr/bin/env bash
set -euo pipefail
study=$(realpath "$(dirname "$0")")
base="$RUNNER_TEMP"
# The stock test, boot parameters and assertions are unchanged. A standalone
# logcat listener records surface events even when the test clears its log.
sed '/^python3 scripts\/rotate\.py/i adb logcat -v threadtime -s IslandSurfaceLab:I GLThread:W SurfaceSyncGroup:W > "$RUNNER_TEMP/surface.log" &' scripts/avd.sh > "$base/avd-trace.sh"
template="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.8.stable/android_debug.apk"
cp "$template" "$base/stock-template.apk"
restore_template() { cp "$base/stock-template.apk" "$template"; }
trap restore_template EXIT
for case in A1 B1 B2 A2; do
  mode=trace
  if [[ "$case" == B* ]]; then mode=recover; fi
  echo "BEGIN $case $mode"
  cp "$base/egl-$mode/template-debug.apk" "$template"
  export RUNNER_TEMP="$base/$case"
  mkdir -p "$RUNNER_TEMP"
  status=0
  timeout 9m bash "$base/avd-trace.sh" > "$RUNNER_TEMP/trial.log" 2>&1 || status=$?
  echo "$case $mode exit=$status" | tee -a "$base/results"
  awk '/Motion Lab hero|cold start through Game test|returned from Motion Lab|^PASS landscape|^PASS portrait|BEGIN HOME|PASS HOME cycle|Verified post-HOME jump|FAIL rapid HOME|Resume timeline|No new frame|RuntimeError|^Error:/' "$RUNNER_TEMP/trial.log"
  if [[ -f "$RUNNER_TEMP/surface.log" ]]; then
    cat "$RUNNER_TEMP/surface.log"
  fi
  if ! grep -q 'BEGIN HOME' "$RUNNER_TEMP/trial.log"; then tail -45 "$RUNNER_TEMP/trial.log"; fi
  timeout 30 "$ANDROID_HOME/platform-tools/adb" wait-for-disconnect
done
cat "$base/results"
if grep -vq ' exit=0$' "$base/results"; then exit 1; fi
