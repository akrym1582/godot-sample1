#!/usr/bin/env bash
# Build from a committed tree so local imports and developer clips cannot leak into the package.
set -euo pipefail
export LC_ALL=C
repo=$(git rev-parse --show-toplevel)
revision=$(git -C "$repo" rev-parse HEAD)
mode=${1:?Use arm64 or avd}
case "$mode" in
  arm64) abi=arm64-v8a; preset="Android Rig Preview" ;;
  avd) abi=x86_64; preset="Android Rig Preview CI" ;;
  *) exit 2 ;;
esac
apk=$(realpath -m "${2:?Supply an APK output path}")
stage=$(mktemp -d "${RUNNER_TEMP:-/tmp}/island-rig.XXXXXXXX")
trap 'if [[ ${KEEP_RIG_STAGE:-0} == 1 ]]; then echo "Staged project $stage"; else python3 -c "from pathlib import Path; from shutil import rmtree; import sys; p=Path(sys.argv[1]); assert p.name.startswith(\"island-rig.\"); rmtree(p)" "$stage"; fi' EXIT
mkdir -p "$(dirname "$apk")"
git -C "$repo" archive "$revision" | tar -x -C "$stage"
cd "$stage"
mkdir preview_data
printf '\n[rig_preview]\nrevision="%s"\n' "$revision" >> project.godot

godot --headless --import > import.log 2>&1 || { tail -80 import.log; exit 1; }
if grep -E 'SCRIPT ERROR|^ERROR:' import.log; then exit 1; fi
godot --headless --script tests/write_notices.gd
godot --headless --script tools/single_humanoid/profile_dump.gd | tail -n +3 > profile.json
# Keep source GLBs out of the exported project and let ResourceLoader read PackedScenes.
mkdir -p build
touch build/.gdignore
python3 tools/single_humanoid/build.py --profile profile.json --out "$stage/build/rig"
sha256sum build/rig/*.glb
godot --headless --script preview/stage.gd -- "$stage/build/rig" > stage.log 2>&1 || { cat stage.log; exit 1; }
cat stage.log
if grep -E 'SCRIPT ERROR|^ERROR:' stage.log; then exit 1; fi
godot --headless --fixed-fps 60 --script tests/rig_preview_lod.gd -- --wafuku > lod.log 2>&1 || { cat lod.log; exit 1; }
cat lod.log
if grep -E 'SCRIPT ERROR|^ERROR:' lod.log; then exit 1; fi
godot --headless --export-debug "$preset" "$apk" > export.log 2>&1 || { tail -120 export.log; exit 1; }
if grep -E 'SCRIPT ERROR|^ERROR:' export.log; then exit 1; fi

tools="$ANDROID_HOME/build-tools/36.1.0"
"$tools/apksigner" verify --verbose --print-certs "$apk"
"$tools/aapt" dump badging "$apk" | sed -n '/^package:/p; /^application-label:/p; /^native-code:/p'
unzip -Z1 "$apk" > contents.txt
test "$(awk -F/ '/^lib\/.*\.so$/{print $2}' contents.txt | sort -u)" = "$abi"
test "$(grep -c '^assets/preview_data/.*\.scn$' contents.txt)" = 2
grep -Fx assets/preview_data/Traveler.scn contents.txt
grep -Fx assets/preview_data/TravelFar.scn contents.txt
grep -Fx assets/tools/motion/profiles/traveler.json contents.txt
if grep -E '^assets/(build/|.*ACCAD|.*KayKit)' contents.txt; then exit 1; fi
sha256sum "$apk"
printf 'Preview revision %s\n' "$revision"
