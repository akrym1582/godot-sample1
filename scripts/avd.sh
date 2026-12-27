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
"$ANDROID_HOME/emulator/emulator" -avd island -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader -accel on -memory 3072 -cores 2 > "$RUNNER_TEMP/boot.log" 2>&1 &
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
adb shell settings put system user_rotation 1
adb install -r "$apk"
pkg=org.islandlife.ci
launch() {
  adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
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
adb shell wm size
adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' || true
adb exec-out screencap -p > "$RUNNER_TEMP/start.png"
file "$RUNNER_TEMP/start.png"
sleep 2
adb shell input swipe 124 370 124 354 2000
wait_log moving
wait_log stopped
adb shell input tap 860 398
wait_log jump
if adb logcat -d -v brief | grep -E 'E/godot.*ERROR:'; then exit 1; fi
adb logcat -c
adb shell input keyevent HOME
wait_log paused
launch
wait_log resumed
adb logcat -c
adb shell input swipe 124 370 124 354 2000
wait_log moving
wait_log stopped
adb shell pidof "$pkg"
