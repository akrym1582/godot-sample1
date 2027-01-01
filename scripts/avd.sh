#!/usr/bin/env bash
set -euo pipefail
export PATH="$ANDROID_HOME/platform-tools:$PATH"
adb version
if [[ ! ${RIG_PREVIEW_REVISION:-} ]]; then
  PANEL_VARIANT=trial exec bash tools/cloth/native/avd-panel.sh "${1:?Path to the disposable x86_64 D replay APK}"
fi
apk="$PWD/build/CI.apk"
pkg=org.islandlife.rigpreview.ci
bash scripts/rig_preview.sh avd "$apk"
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
# Boot at the test resolution. Changing the display twice while Launcher3
# is starting on SwiftShader can leave its ANR dialog holding input focus.
config="$ANDROID_AVD_HOME/island.avd/config.ini"
sed -i -E '/^hw\.lcd\.(width|height|density)[[:space:]]*=/d' "$config"
printf '\nhw.lcd.width=540\nhw.lcd.height=960\nhw.lcd.density=180\n' >> "$config"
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
adb shell wm size
adb shell wm density
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r "$apk"
bash scripts/touch/build.sh
adb install "$RUNNER_TEMP/touch-test.apk"
python3 scripts/rotate.py "$pkg"
