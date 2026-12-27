#!/usr/bin/env bash
set -euo pipefail
export PATH="$ANDROID_HOME/platform-tools:$PATH"
adb version
apk="$PWD/build/CI.apk"
godot --headless --export-debug "Android CI" "$apk"
"$ANDROID_HOME/build-tools/36.1.0/apksigner" verify "$apk"
test "$(unzip -Z1 "$apk" | awk -F/ '/^lib\/.*\.so$/{print $2}' | sort -u)" = x86_64
sudo chown "$USER" /dev/kvm
test -w /dev/kvm
image='system-images;android-35;default;x86_64'
bin="$ANDROID_HOME/cmdline-tools/latest/bin"
"$bin/sdkmanager" emulator "$image"
export ANDROID_AVD_HOME="$RUNNER_TEMP/avd"
mkdir -p "$ANDROID_AVD_HOME"
echo no | "$bin/avdmanager" create avd -n island -p "$ANDROID_AVD_HOME/island.avd" -k "$image" --device pixel_6
"$ANDROID_HOME/emulator/emulator" -avd island -no-window -no-audio -no-snapshot -no-boot-anim -gpu swangle -accel on -memory 3072 -cores 2 > "$RUNNER_TEMP/boot.log" 2>&1 &
pid=$!
trap 'kill "$pid" || true' EXIT
for i in {1..90}; do
  kill -0 "$pid" || { tail "$RUNNER_TEMP/boot.log"; exit 1; }
  if [[ $(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r') == 1 ]]; then break; fi
  sleep 2
done
test "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1
adb shell input keyevent 82
adb shell wm dismiss-keyguard
adb shell wm size 540x960
adb shell wm density 180
adb shell settings put system accelerometer_rotation 0
# Match the portrait launcher. HOME must exercise pause without a simultaneous
# two-way surface rotation on the software renderer.
adb shell settings put system user_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r "$apk"
pkg=org.islandlife.ci
launch() {
  adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$pkg/com.godot.game.GodotAppLauncher"
}
wait_log() {
  for i in {1..30}; do
    if adb logcat -d -v brief | grep -F "IslandLife $1" > /dev/null; then
      echo "PASS $1"
      return
    fi
    sleep 1
  done
  adb logcat -d -v brief | grep -Ei 'godot|IslandLife|AndroidRuntime' | tail -60
  exit 1
}
adb logcat -c
launch
wait_log ready
wait_log controls
adb logcat -d -v brief | grep 'IslandLife controls'
adb logcat -d -v brief | grep "IslandLife profile"
adb shell dumpsys meminfo "$pkg" | grep -E "TOTAL PSS|TOTAL RSS" || true
adb shell wm size
adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' || true
adb exec-out screencap -p > "$RUNNER_TEMP/start.png"
file "$RUNNER_TEMP/start.png"
# The sensor may override user_rotation on a cold boot. Map the
# expanded canvas controls to the actual physical viewport.
read -r w h < <(python3 - "$RUNNER_TEMP/start.png" <<'PYTHON'
import struct, sys
with open(sys.argv[1], "rb") as screen:
    print(*struct.unpack(">II",screen.read(24)[16:]))
PYTHON
)
scale=$((w * 1000 / 960))
if (( h * 1000 / 540 < scale )); then scale=$((h * 1000 / 540)); fi
walk() {
  local x=$((124 * scale / 1000))
  adb shell input swipe "$x" "$((h-170*scale/1000))" "$x" "$((h-186*scale/1000))" 2000
  wait_log moving
  wait_log stopped
}
sleep 2
walk
adb shell input tap "$((w-100*scale/1000))" "$((h-142*scale/1000))"
wait_log jump
if adb logcat -d -v brief | grep -E 'E/godot.*ERROR:'; then exit 1; fi
adb logcat -c
initial_pid=$(adb shell pidof "$pkg")
adb shell input keyevent HOME
wait_log paused
# Let the launcher finish the HOME animation before restoring the task.
sleep 2
launch
wait_log resumed
adb logcat -c
sleep 2
walk
test "$(adb shell pidof "$pkg")" = "$initial_pid"
echo "PASS same process after HOME"

# Only adb touches drive the actual wardrobe. Verify visible state via CI-only logs.
read -r ox oy bx by cx cy ax ay < <(python3 - "$w" "$h" <<'PYTHON'
import sys
w,h = map(int,sys.argv[1:])
s = min(w/960,h/540)
W,H = w/s,h/s
if H>W:
    u = min(W/528,(H-340)/500)
    x,y = (W-480*u)/2,H-502*u
else:
    u = min(H/540,W/880)
    x,y = W-508*u,(H-484*u)/2
print(*(round(a*s) for a in [W-273,50,x+175*u,y+330*u,x+70*u,y+444*u,x+384*u,y+444*u]))
PYTHON
)
try_bob() {
  adb logcat -c
  adb shell input tap "$ox" "$oy"
  wait_log 'closet open Ponytail'
  adb shell input tap "$bx" "$by"
  wait_log 'closet preview Bob'
}
try_bob
adb shell input tap "$cx" "$cy"
wait_log 'closet Cancel Ponytail'
try_bob
adb shell input tap "$ax" "$ay"
wait_log 'closet Apply Bob'
adb shell am force-stop "$pkg"
adb logcat -c
launch
wait_log 'restored Bob'
wait_log controls
adb shell am force-stop "$pkg"
adb shell "run-as $pkg sh -c 'echo broken > files/wardrobe.json'"
adb logcat -c
launch
wait_log 'restored Ponytail'
wait_log controls
if adb logcat -d -v brief | grep -E 'E/godot.*ERROR:'; then exit 1; fi
