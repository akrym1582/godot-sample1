#!/usr/bin/env bash
# Ship the ordinary ARM64 entry point under a separate package for private trials.
set -euo pipefail
revision=$(git rev-parse HEAD)
apk=$(realpath -m "${1:?Provide an APK output path}")
case "${2:-walk}" in
  walk) suffix=walktrial; label='IslandLife Walk Trial'; code=22; version=0.22-walk.1 ;;
  motion) suffix=motiontrial; label='IslandLife Motion Trial'; code=28; version=0.27-sleeve-wrists.1 ;;
  *) echo "Expected walk or motion trial" >&2; exit 2 ;;
esac
stage=$(mktemp -d "${TMPDIR:-/tmp}/island-walk.XXXXXXXX")
mkdir -p "$(dirname "$apk")"
git archive "$revision" | tar -x -C "$stage"
cd "$stage"
printf 'Trial project %s for %s\n' "$stage" "$revision"
sed -i "s/package\/unique_name=\"org.islandlife.prototype\"/package\/unique_name=\"org.islandlife.$suffix\"/
  s/package\/name=\"IslandLife\"/package\/name=\"$label\"/
  s/version\/code=19/version\/code=$code/
  s/version\/name=\"0.19\"/version\/name=\"$version\"/" export_presets.cfg
run() {
  godot --headless "$@" > build/last.log 2>&1 || { tail -100 build/last.log; return 1; }
  if grep -E 'SCRIPT ERROR|^ERROR:' build/last.log; then return 1; fi
}
mkdir -p build
touch build/.gdignore
run --import
run --script tests/write_notices.gd
run --export-debug Android "$apk"
tools="$ANDROID_HOME/build-tools/36.1.0"
"$tools/apksigner" verify --verbose --print-certs "$apk"
"$tools/aapt" dump badging "$apk" | sed -n '/^package:/p; /^application-label:/p; /^native-code:/p'
unzip -Z1 "$apk" > build/contents.txt
test "$(awk -F/ '/^lib\/.*\.so$/{print $2}' build/contents.txt | sort -u)" = arm64-v8a
for resource in TravelFar.scn Traveler.scn Female1Walk.res Female1Flight.res Female1Touchdown.res; do
  grep -Fx "assets/avatar/humanoid/$resource" build/contents.txt
done
if grep -Ei '\.(bvh|fbx)$|ACCADRun|KayKit' build/contents.txt; then exit 1; fi
for resource in catalog.json models.json ExternalMotions.res; do
  grep -Fx "assets/motion_lab/$resource" build/contents.txt
done
for profile in contract traveler-default traveler-soft-study traveler-sleeve-study traveler-inertial-study; do
  grep -Fx "assets/avatar/cloth/$profile.json" build/contents.txt
done
unzip -p "$apk" assets/GodotNotices.txt | cmp - GodotNotices.txt
sha256sum "$apk"
