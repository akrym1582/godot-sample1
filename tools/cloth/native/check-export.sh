#!/usr/bin/env bash
# Diagnostic exports only. Run from project root with an already configured
# Godot 4.8 Android debug SDK. Never overwrite the source project or presets.
set -euo pipefail
root=$(realpath "${1:?external build-panel.sh work directory}")
tools="${ANDROID_HOME:?}/build-tools/36.1.0"
stage=$(mktemp -d "$root/verify.XXXXXXXX")
echo "$stage"
git ls-files -z -- . ':!art' | tar --null -T - -cf - | tar -xf - -C "$stage"
# The ordinary project hides the Blender originals. Only these three
# derived metric files belong in the disposable replay.
mkdir -p "$stage/art/cloth"
cp art/cloth/{intrinsic,spread-cut,local-folds}.json "$stage/art/cloth/"
if [[ ${PANEL_VARIANT:-classic} == bag ]]; then
    cp art/cloth/{pocket,pocket-oriented}.json "$stage/art/cloth/"
fi
cd "$stage"
sed -i '/^\[preset\.2\]$/,$d' export_presets.cfg
# Fresh local key for installation verification only. Never use a release key.
export PANEL_PASS
PANEL_PASS=$(openssl rand -hex 20)
keytool -genkeypair -alias panel -keyalg RSA -keysize 2048 -validity 3 -dname CN=Verification -keystore "$stage.p12" -storepass:env PANEL_PASS
trap 'unset PANEL_PASS; unlink "$stage.p12"' EXIT
mkdir panel
for abi in arm64-v8a x86_64 linux; do
    mkdir "panel/$abi"
    cp "$root/$abi/libpanel.so" "panel/$abi/"
    cmp "$root/$abi/THIRD_PARTY.txt" "$root/linux/THIRD_PARTY.txt"
done
cp "$root/linux/THIRD_PARTY.txt" panel/
cat >panel/sleeve.gdextension <<'EOF'
[configuration]
entry_symbol = "sleeve_init"
compatibility_minimum = "4.8"
[libraries]
linux.debug.x86_64 = "res://panel/linux/libpanel.so"
android.debug.arm64 = "res://panel/arm64-v8a/libpanel.so"
android.debug.x86_64 = "res://panel/x86_64/libpanel.so"
EOF
sed -i 's/include_filter="/include_filter="panel\/THIRD_PARTY.txt,art\/cloth\/*.json,motion_lab\/research-models.json,/;s/org.islandlife.motiontrial.ci"/org.islandlife.panelverify.x86"/;s/org.islandlife.motiontrial"/org.islandlife.panelverify.arm"/;s/package\/name="IslandLife Motion Trial"/package\/name="Panel verification"/;s/,motion_lab\/research-models.json,/,/;s/,avatar\/humanoid\/Traveler.scn,avatar\/humanoid\/TravelFar.scn,/,/;s/,avatar\/cloth\/traveler-[^,]*\.json//g;s/exclude_filter="art\/\*,/exclude_filter="/' export_presets.cfg
# Android runs the same opt-in touch replay. Production filters/presets stay intact.
sed -i 's/,tests\/\*,/,/;s/package\/signed=false/package\/signed=false\ncommand_line\/extra_args="--fixed-fps 60 -- near user:\/\/panel 60 --cloth-research --continuous-sleeve-study --sleeve-cut-study --intrinsic-study --local-folds --strain-rates --coupled-sleeve --swept-arm --arm-local --native-panel --fit-supports --sync-contact --jolt-folds"/' export_presets.cfg
cp project.godot "$stage.project"
if [[ ${PANEL_VARIANT:-classic} == bag ]]; then
    sed -i 's/--jolt-folds"/--jolt-folds --pocket-sleeves --surface-fit --rim-contact --face-sweep --bag-trial --both-lods"/' export_presets.cfg
fi
# Export templates may discard command-line script overrides (Godot
# main/main.cpp, OVERRIDE_PATH_ENABLED). Use a real project MainLoop in
# the staging copy only. Its base runs the original touch replay.
cat >panel/replay.gd <<'EOF'
class_name PanelReplay
extends "res://tests/cloth_transfer.gd"

func _initialize() -> void:
	print("PANEL_BOOT ",OS.get_name())
	super._initialize()
EOF
cat >panel/empty.tscn <<'EOF'
[gd_scene format=3]

[node name="ReplayHost" type="Node"]
EOF
sed -i '/^run\/main_scene=/c\run/main_scene="res://panel/empty.tscn"\nrun/main_loop_type="PanelReplay"' project.godot
godot --headless --import >import.log 2>&1
godot --headless --script tests/write_notices.gd
# Exercise the staged resources and native class before signing either ABI.
args=$(sed -n 's/^command_line\/extra_args="\(.*\)"$/\1/p' export_presets.cfg | sort -u)
read -r -a replay <<< "$args"
timeout 360 godot --headless --resolution 540x960 "${replay[@]}" >replay.log 2>&1 || { tail -40 replay.log;exit 1; }
grep -E 'NATIVE panel-|PANEL_REPLAY_' replay.log
grep -q PANEL_BOOT replay.log
grep -q "PANEL_MOTION peak .* reversed true launches 2 air true landed_stopped true" replay.log
grep -q PANEL_REPLAY_PASS replay.log
if grep -Eq 'SCRIPT ERROR|^ERROR:' replay.log;then exit 1;fi
package_pair() {
for abi in arm64-v8a x86_64;do
    preset=Android
    if [[ $abi == x86_64 ]];then preset="Android CI";fi
    apk="$stage$1-$abi.apk"
    godot --headless --export-debug "$preset" "$stage-raw.apk" >"$abi.log" 2>&1 || { tail -40 "$abi.log";exit 1; }
    "$tools/zipalign" -f -P 16 4 "$stage-raw.apk" "$stage-aligned.apk"
    "$tools/apksigner" sign --ks "$stage.p12" --ks-pass env:PANEL_PASS --out "$apk" "$stage-aligned.apk"
    "$tools/apksigner" verify --verbose --print-certs "$apk"
    "$tools/zipalign" -c -P 16 -v 4 "$apk" >"$abi.align"
    tail -1 "$abi.align"
    "$tools/aapt" dump badging "$apk" | sed -n '/^package:/p; /^native-code:/p; /sdkVersion:/p; /targetSdkVersion:/p'
    python3 tools/cloth/native/check-package.py "$apk" "$abi" "$root/$abi/libpanel.so" "$2"
    sha256sum "$apk"
done
}
package_pair "" replay
if [[ ${PANEL_VARIANT:-classic} == bag ]]; then
    # Normal UI launch with no fixed rendering rate, no replay main loop.
    cp "$stage.project" project.godot
    unlink panel/replay.gd
    unlink panel/empty.tscn
    sed -i 's/--fixed-fps 60 -- near user:\/\/panel 60 /-- /;s/ --both-lods//;s/exclude_filter="/exclude_filter="tests\/*,/;s/panelverify/bagverify/g;s/^version\/code=.*/version\/code=35/;s/^version\/name=.*/version\/name="0.34-verify"/' export_presets.cfg
    godot --headless --import >ui-import.log 2>&1
    package_pair "-ui" ui
fi
