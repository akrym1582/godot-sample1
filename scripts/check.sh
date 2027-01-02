#!/usr/bin/env bash
set -euo pipefail
mkdir -p build
touch build/.gdignore
exec > >(tee build/tests.log) 2>&1
godot --version | grep '^4\.8\.stable\.official\.6b1d9928d'
run() {
  local extra=()
  if [[ ${1:-} != --import && ${RESEARCH:-} == true ]]; then
    if [[ " $* " != *" -- "* ]]; then extra+=(--); fi
    extra+=(--cloth-research)
  fi
  timeout "${ISLAND_TEST_BUDGET:-120}" godot --headless --path . "$@" "${extra[@]}" 2>&1 | tee build/last.log
  ! grep -Eq '(SCRIPT ERROR|^ERROR:)' build/last.log || exit 1
}
if [[ ${1:-} != research ]]; then
  if [[ ! -s panel/master.json ]]; then
    echo 'Tailored D assets are missing. Run: bash scripts/prepare-d.sh' >&2
    exit 1
  fi
  run --import
  run --quit-after 5
  run --fixed-fps 60 --script res://tests/tailored_bag_ui.gd
  run --fixed-fps 60 --script res://tests/motion_fingers.gd
  run --fixed-fps 60 --script res://tests/kaykit_jump.gd
  if [[ ${1:-} != ui ]]; then
    ISLAND_TEST_BUDGET=360 run --fixed-fps 60 --script res://tests/cloth_transfer.gd -- near build/native 60 --both-lods
  fi
  if [[ ${1:-} == apk ]]; then
    bash tools/cloth/native/export-bag.sh arm64-v8a "$PWD/build/IslandLife.apk"
  fi
  exit
fi

# Comparative and legacy regressions run exclusively with the research registry.
RESEARCH=true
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
