#!/usr/bin/env bash
set -euo pipefail
mkdir -p build
touch build/.gdignore
exec > >(tee build/tests.log) 2>&1
godot --version | grep '^4\.8\.stable\.official\.6b1d9928d'
run() {
  timeout 120 godot --headless --path . "$@" 2>&1 | tee build/last.log
  ! grep -Eq '(SCRIPT ERROR|^ERROR:)' build/last.log || exit 1
}
run --import
run --quit-after 5
run --script res://tests/write_notices.gd
run --script res://tests/run_tests.gd
run --script res://tests/smoke_test.gd
run --fixed-fps 60 --script res://tests/movement.gd
run --fixed-fps 60 --script res://tests/rotation.gd
run --fixed-fps 60 --script res://tests/rig.gd
run --fixed-fps 60 --script res://tests/secondary.gd
run --fixed-fps 60 --script res://tests/fold_skin.gd
run --fixed-fps 60 --script res://tests/pivots.gd
run --fixed-fps 60 --script res://tests/posture.gd
run --fixed-fps 60 --script res://tests/axis.gd
run --fixed-fps 60 --script res://tests/follow_through.gd
run --fixed-fps 60 --script res://tests/turn_drape.gd
run --fixed-fps 60 --script res://tests/turn_drape.gd -- --shift
run --fixed-fps 60 --script res://tests/tube.gd -- --tube
run --fixed-fps 60 --script res://tests/kosode.gd -- --kosode
run --fixed-fps 60 --script res://tests/wafuku.gd -- --wafuku
run --fixed-fps 60 --script res://tests/gear.gd -- --wafuku
run --fixed-fps 60 --script res://tests/footwork.gd
run --fixed-fps 60 --script res://tests/corners.gd
run --fixed-fps 60 --script res://tests/routes.gd
run --fixed-fps 60 --script res://tests/stride.gd -- --wafuku
run --fixed-fps 60 --script res://tests/action_stride.gd -- --wafuku
run --fixed-fps 60 --script res://tests/routes.gd -- --stride --wafuku
if [[ ${1:-} == apk ]]; then
  apk="$PWD/build/IslandLife.apk"
  run --export-debug Android "$apk"
  test -s "$apk"
  unzip -Z1 "$apk" > build/contents.txt
  if grep -Eiq 'wardrobe|catalog[.]tres' build/contents.txt; then exit 1; fi
  for mesh in Traveler TravelFar; do
    grep -q "^assets/.godot/imported/$mesh[.]glb-.*[.]scn$" build/contents.txt
  done
  if grep -Ei '^assets/(art/|avatar/(head|hand|haori)[.]tres)|[.]blend$' build/contents.txt; then exit 1; fi
  echo "PASS fixed hero packaged without customization assets"
  unzip -p "$apk" assets/GodotNotices.txt | cmp - GodotNotices.txt
  unzip -p "$apk" assets/notices.gdc > build/notices.gdc
  test -s build/notices.gdc
  echo "PASS packaged notices and UI script"
  "$ANDROID_HOME/build-tools/36.1.0/apksigner" verify --verbose "$apk"
  test "$(unzip -Z1 "$apk" | awk -F/ '/^lib\/.*\.so$/{print $2}' | sort -u)" = arm64-v8a
  git rev-parse HEAD > build/commit.txt
  (cd build && sha256sum IslandLife.apk | tee SHA256SUMS && sha256sum -c SHA256SUMS)
fi
