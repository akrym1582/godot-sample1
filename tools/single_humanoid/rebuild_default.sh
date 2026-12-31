#!/usr/bin/env bash
# Rebuild the committed runtime resources. The source BVH stays outside the project.
set -euo pipefail
source_bvh=$(realpath "${1:?Provide Female1_B03_Walk1.bvh from the official ACCAD Female 1 archive}")
output=$(realpath -m "${2:?Provide an output directory}")
cd "$(git rev-parse --show-toplevel)"
printf '%s  %s\n' 10acc687217a734ed2cb06e4f8d8e842a86a0f5f6946c03db7a93f07eba5edd3 "$source_bvh" | sha256sum -c
mkdir -p "$output"
work=$(mktemp -d "${TMPDIR:-/tmp}/island-default.XXXXXXXX")
echo "Intermediate files: $work"
godot --headless --import
godot --headless --script tools/single_humanoid/profile_dump.gd | tail -n +3 > "$work/profile.json"
python3 tools/single_humanoid/build.py --profile "$work/profile.json" --out "$work/rig"
godot --headless --script tools/single_humanoid/pack_bodies.gd -- "$work/rig" "$output"
blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P tools/motion/retarget.py -- "$source_bvh" \
  --profile tools/humanoid_study/accad-female1-v1.json --name ACCADWalkCycle \
  --crop 93 131 --alignment direction --height-offset -.099 --trajectory --out "$work/retarget"
blender -b --factory-startup --disable-autoexec "$work/retarget/ACCADWalkCycle.blend" --python-exit-code 1 \
  -P tools/humanoid_study/wrist_guard.py -- --metadata "$work/retarget/ACCADWalkCycle.json" \
  --name ACCADWalkWrist --out "$work/wrist"
godot --headless --script tools/single_humanoid/pack_walk.gd -- "$work/wrist/ACCADWalkWrist.glb" "$output/Female1Walk.res"
sha256sum "$output"/{Traveler.scn,TravelFar.scn,Female1Walk.res}
if [[ -n ${3:-} ]]; then
  air_bvh=$(realpath "$3")
  printf '%s  %s\n' a2f8efc0e32b091c602bd66ad6345babf55cd11cfbd9b8d08523e3f2dea0c5d2 "$air_bvh" | sha256sum -c
  blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
    -P tools/motion/retarget.py -- "$air_bvh" \
    --profile tools/humanoid_study/accad-female1-v1.json --name ACCADC20 \
    --crop 15 100 --alignment direction --trajectory --out "$work/air"
  blender -b --factory-startup --disable-autoexec "$work/air/ACCADC20.blend" --python-exit-code 1 \
    -P tools/humanoid_study/wrist_guard.py -- --metadata "$work/air/ACCADC20.json" \
    --name ACCADC20Wrist --out "$work/air-wrist"
  godot --headless --script tools/single_humanoid/pack_air.gd -- "$work/air-wrist/ACCADC20Wrist.glb" "$output"
  sha256sum "$output"/{Female1Flight.res,Female1Touchdown.res}
fi
