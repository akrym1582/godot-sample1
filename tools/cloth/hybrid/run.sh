#!/usr/bin/env bash
# Developer study, using the standard Prepared Tailored D checkout.
set -euo pipefail
out=$(realpath -m "${1:?Provide a new output directory outside the checkout}")
cd "$(git rev-parse --show-toplevel)"
mkdir "$out"
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- record "$out/drivers.json"
blender -b art/Traveler-Game-Master.blend -t 4 --disable-autoexec --python-exit-code 1 \
    -P tools/cloth/hybrid/bake.py -- "$out/drivers.json" "$out/cache.json"
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- compare "$out/cache.json" "$out/metrics.json"
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- stress "$out/cache.json"
