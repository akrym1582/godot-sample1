#!/usr/bin/env bash
# Export into a new staging directory. The regular app assets stay in place.
set -euo pipefail
master=$(realpath "${1:?Provide Traveler-Game-Master.blend}")
output=$(realpath -m "${2:?Provide a staging directory outside the checkout}")
cd "$(git rev-parse --show-toplevel)"
mkdir "$output"
blender -b "$master" -t 3 --disable-autoexec --python-exit-code 1 \
  -P tools/single_humanoid/export_master.py -- "$output"
godot --headless --script tools/single_humanoid/pack_bodies.gd -- "$output" "$output"
