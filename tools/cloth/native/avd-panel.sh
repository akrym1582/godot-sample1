#!/usr/bin/env bash
# Only for an ephemeral CI runner with its own empty Android home.
set -euo pipefail
: "${RUNNER_TEMP:?}"
: "${ANDROID_HOME:?}"
[[ ${GITHUB_ACTIONS:-} == true && -f ${1:?x86_64 verification APK} ]]
export PATH="$ANDROID_HOME/platform-tools:$PATH"
sudo chown "$USER" /dev/kvm
image='system-images;android-35;default;x86_64'
bin="$ANDROID_HOME/cmdline-tools/latest/bin"
"$bin/sdkmanager" emulator "$image"
export ANDROID_AVD_HOME="$RUNNER_TEMP/panel-avd"
mkdir -p "$ANDROID_AVD_HOME"
echo no | "$bin/avdmanager" create avd -n panel -p "$ANDROID_AVD_HOME/panel.avd" -k "$image" --device pixel_6
config="$ANDROID_AVD_HOME/panel.avd/config.ini"
sed -i -E '/^hw\.lcd\.(width|height|density)[[:space:]]*=/d' "$config"
printf '\nhw.lcd.width=540\nhw.lcd.height=960\nhw.lcd.density=180\n' >> "$config"
"$ANDROID_HOME/emulator/emulator" -avd panel -no-window -no-audio -no-snapshot -no-boot-anim -gpu swangle -accel on -memory 3072 -cores 2 > "$RUNNER_TEMP/panel-boot.log" 2>&1 &
pid=$!
trap 'kill "$pid" || true' EXIT
for i in {1..100}; do
    kill -0 "$pid"
    if [[ $(adb shell getprop sys.boot_completed | tr -d '\r') == 1 ]]; then break; fi
    sleep 2
done
test "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1
# Match the normal portrait boot. Do not launch into a configuration
# change during startup or relaunch if the process dies.
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 0
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell input keyevent 82
adb shell wm dismiss-keyguard
adb install "$1"
adb shell am wait-for-broadcast-idle
for i in {1..30}; do
    if adb shell dumpsys window | grep -i 'mCurrentFocus=.*launcher3'; then break;fi
    sleep 1
done
adb shell dumpsys window | grep -i 'mCurrentFocus=.*launcher3'
adb shell wm size
adb shell wm density
adb logcat -c
# Capture from launch, including the one-shot backend marker, even if
# SwiftShader or another component turns over the ring buffer.
log="$RUNNER_TEMP/panel.log"
adb logcat >"$log" &
reader=$!
trap 'kill "$reader" "$pid" || true' EXIT
adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n org.islandlife.panelverify.x86/com.godot.game.GodotAppLauncher
# One classic run has 420 input ticks. D runs 2 x (420 + 612) ticks,
# including actual SwiftShader draws. Keep every step and all assertions.
polls=120
if [[ ${PANEL_VARIANT:-classic} != classic ]];then polls=720;fi
for ((i=0;i<polls;i++));do
    sleep 2
    kill -0 "$reader"
    if grep -q 'PANEL_REPLAY_' "$log";then break;fi
    if grep -qE 'Motion Lab frame|Fatal signal|FATAL EXCEPTION|SCRIPT ERROR|Force quitting Godot instance' "$log";then break;fi
done
grep -Ei 'godot|crash|PANEL_REPLAY_|NATIVE panel-|FATAL EXCEPTION' "$log" | grep -vE 'IslandLife frame|Motion Lab frame' | tail -100
grep -E 'PANEL_MOTION|PANEL_BOOT|PANEL_REPLAY_|NATIVE panel-' "$log"
grep -q 'PANEL_MOTION peak .* reversed true launches 2 air true landed_stopped true' "$log"
if [[ ${PANEL_VARIANT:-classic} != classic ]]; then
    test "$(grep -c 'PANEL_MOTION peak .* reversed true launches 2 air true landed_stopped true' "$log")" -eq 2
    grep -E 'BAG_LOD |BAG_REST ' "$log"
    for lod in near far;do grep -q "BAG_LOD $lod " "$log";done
    for side in 0 1;do
        test "$(grep -c "NATIVE panel-sweep-v1 side $side steps " "$log")" -eq 2
        test "$(grep -c "BAG_REST 2 side $side " "$log")" -eq 2
    done
else
    for side in 0 1;do grep -q "NATIVE panel-jph-dihedral-v1 side $side steps" "$log"; done
fi
grep -q 'PANEL_BOOT Android' "$log"
grep -q 'PANEL_REPLAY_PASS' "$log"
if grep -Eq 'SCRIPT ERROR|PANEL_REPLAY_FAIL|Fatal signal|FATAL EXCEPTION|E godot *: ERROR:' "$log";then exit 1;fi

if [[ ${PANEL_VARIANT:-classic} != classic ]]; then
    adb shell am force-stop org.islandlife.panelverify.x86
    if [[ ${PANEL_VARIANT:-classic} == trial ]]; then
        for probe in kaykit_jump face_android hand_review; do
            case "$probe" in
                kaykit_jump) marker=KAYKIT_REPLAY; evidence=SHORT_JUMP; limit=410; filename=kaykit-api35;;
                face_android) marker=FACE_ANDROID; evidence=FACE_EXPRESSIONS; limit=120; filename=face-api35;;
                # This probe draws 1,920 frames across both LODs and both
                # comparison orders on SwiftShader.
                hand_review) marker=HAND_REVIEW; evidence=HAND_REVIEW; limit=340; filename=hand-review-api35;;
            esac
            adb install -r "${1%-x86_64.apk}-$probe-x86_64.apk"
            adb logcat -c
            probe_log="$RUNNER_TEMP/$filename.log"
            adb logcat -v brief >"$probe_log" &
            probe_reader=$!
            trap 'kill "$probe_reader" "$reader" "$pid" 2>/dev/null || true' EXIT
            adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n org.islandlife.panelverify.x86/com.godot.game.GodotAppLauncher
            for ((i=0;i<limit;i++)); do
                if grep -qE "${marker}_(PASS|FAIL)|SCRIPT ERROR|Fatal signal|FATAL EXCEPTION" "$probe_log"; then break; fi
                kill -0 "$probe_reader"
                sleep 2
            done
            grep -E "$marker|$evidence|FACE_MESH|SCRIPT ERROR|Fatal signal" "$probe_log"
            grep -q "${marker}_PASS Android" "$probe_log"
            if [[ $probe == hand_review ]]; then
                test "$(grep -c 'HAND_REVIEW {' "$probe_log")" = 16
                app=org.islandlife.panelverify.x86
                for shot in $(adb shell "run-as $app ls files" | tr -d '\r' | grep '^hand-review-.*\.jpg$'); do
                    adb exec-out run-as "$app" cat "files/$shot" > "$RUNNER_TEMP/$shot"
                done
            else
                test "$(grep -c "$evidence " "$probe_log")" = 2
            fi
            if grep -Eq "${marker}_FAIL|SCRIPT ERROR|Fatal signal|FATAL EXCEPTION|E/godot.*ERROR:" "$probe_log"; then exit 1; fi
            kill "$probe_reader"
            trap 'kill "$reader" "$pid" || true' EXIT
            adb shell am force-stop org.islandlife.panelverify.x86
        done
    fi
    prior="${1%-x86_64.apk}-previous-x86_64.apk"
    if [[ -f "$prior" ]]; then
        app=org.islandlife.motiontrial.ci
        adb install "$prior"
        adb shell dumpsys package "$app" | grep 'versionCode=36'
        adb shell "run-as $app sh -c 'printf kept > trial-upgrade-marker'"
        adb install -r "${1%-x86_64.apk}-ui-x86_64.apk"
        adb shell dumpsys package "$app" | grep 'versionCode=37'
        test "$(adb shell "run-as $app cat trial-upgrade-marker" | tr -d '\r')" = kept
        echo "TRIAL_UPGRADE_PASS 36 -> 37, app data retained"
    else
        adb install "${1%-x86_64.apk}-ui-x86_64.apk"
    fi
    if [[ ${PANEL_VARIANT:-classic} == trial ]]; then
        PYTHONPATH=scripts python3 -u tools/cloth/native/bag-home.py org.islandlife.motiontrial.ci
    else
        PYTHONPATH=scripts python3 -u tools/cloth/native/bag-home.py org.islandlife.bagverify.x86
    fi
fi
