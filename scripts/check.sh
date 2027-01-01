#!/usr/bin/env bash
set -euo pipefail
mkdir -p build
touch build/.gdignore
exec > >(tee build/tests.log) 2>&1
godot --version | grep '^4\.8\.stable\.official\.6b1d9928d'
run() {
  timeout "${ISLAND_TEST_BUDGET:-120}" godot --headless --path . "$@" 2>&1 | tee build/last.log
  ! grep -Eq '(SCRIPT ERROR|^ERROR:)' build/last.log || exit 1
}
run --import
run --quit-after 5
run --script res://tests/write_notices.gd
run --script res://tests/run_tests.gd
run --script res://tests/smoke_test.gd
run --fixed-fps 60 --script res://tests/motion_lab.gd
# Preserve the old speed and 80-bone physics regressions alongside the default hero checks.
run --fixed-fps 60 --script res://tests/default_humanoid.gd
run --fixed-fps 60 --script res://tests/rotation.gd
run --fixed-fps 60 --script res://tests/movement.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/rotation.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/rig.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/secondary.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/fold_skin.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/pivots.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/posture.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/axis.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/follow_through.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/turn_drape.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/turn_drape.gd -- --shift --legacy-rig
run --fixed-fps 60 --script res://tests/tube.gd -- --tube --legacy-rig
run --fixed-fps 60 --script res://tests/kosode.gd -- --kosode --legacy-rig
run --fixed-fps 60 --script res://tests/wafuku.gd -- --wafuku --legacy-rig
run --fixed-fps 60 --script res://tests/wafuku.gd -- --wafuku
run --fixed-fps 60 --script res://tests/gear.gd -- --wafuku
run --fixed-fps 60 --script res://tests/footwork.gd -- --legacy-rig
run --fixed-fps 60 --script res://tests/corners.gd -- --legacy-rig
# The long route sweeps can exceed two minutes on shared Android CI runners.
ISLAND_TEST_BUDGET=185 run --fixed-fps 60 --script res://tests/routes.gd
run --fixed-fps 60 --script res://tests/stride.gd -- --wafuku --legacy-rig
run --fixed-fps 60 --script res://tests/contact_phase.gd
run --fixed-fps 60 --script res://tests/descent_cloth.gd
run --fixed-fps 60 --script res://tests/descent_cloth.gd -- --rounded
run --fixed-fps 60 --script res://tests/cloth_profiles.gd
run --fixed-fps 60 --script res://tests/sleeve_inertia.gd
run --fixed-fps 60 --script res://tests/sleeve_fabric.gd -- 60 near 8 build/rounded-fabric.jsonl
run --fixed-fps 60 --script res://tests/sleeve_fabric.gd -- 60 near 8 build/seam-study.jsonl --sleeve-seam-study
run --fixed-fps 60 --script res://tests/descent_cloth.gd -- --rounded --sleeve-seam-study
run --fixed-fps 60 --script res://tests/sleeve_fabric.gd -- 60 near 8 build/continuous-sleeve.jsonl --continuous-sleeve-study
run --fixed-fps 60 --script res://tests/descent_cloth.gd -- --rounded --continuous-sleeve-study
run --fixed-fps 60 --script res://tests/action_stride.gd -- --wafuku
ISLAND_TEST_BUDGET=185 run --fixed-fps 60 --script res://tests/routes.gd -- --stride --wafuku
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
  for resource in TravelFar.scn Traveler.scn Female1Walk.res Female1Flight.res Female1Touchdown.res; do
    grep -Fx "assets/avatar/humanoid/$resource" build/contents.txt
  done
  grep -Fx assets/tools/motion/profiles/traveler.json build/contents.txt
  grep -Fx assets/motion_lab/catalog.json build/contents.txt
  grep -Fx assets/motion_lab/ExternalMotions.res build/contents.txt
  grep -Fx assets/motion_lab/models.json build/contents.txt
  for profile in contract traveler-default traveler-soft-study traveler-sleeve-study traveler-inertial-study traveler-woven-sleeve traveler-woven-shaped traveler-continuous-study; do
    grep -Fx "assets/avatar/cloth/$profile.json" build/contents.txt
  done
  if grep -Ei '\.(bvh|fbx)$|ACCADRun|KayKit' build/contents.txt; then exit 1; fi
  echo "PASS fixed 91-bone hero and licensed motion tracks packaged"
  unzip -p "$apk" assets/GodotNotices.txt | cmp - GodotNotices.txt
  unzip -p "$apk" assets/notices.gdc > build/notices.gdc
  test -s build/notices.gdc
  echo "PASS packaged notices and UI script"
  "$ANDROID_HOME/build-tools/36.1.0/apksigner" verify --verbose "$apk"
  test "$(unzip -Z1 "$apk" | awk -F/ '/^lib\/.*\.so$/{print $2}' | sort -u)" = arm64-v8a
  git rev-parse HEAD > build/commit.txt
  (cd build && sha256sum IslandLife.apk | tee SHA256SUMS && sha256sum -c SHA256SUMS)
fi
