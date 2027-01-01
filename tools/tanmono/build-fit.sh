#!/usr/bin/env bash
# Authoring fitting reference. Run from the repository root.
set -euo pipefail
out=$(realpath -m "${1:?Supply a fitting output directory}")
mkdir -p "$out"
blender -b art/Traveler.blend -t 4 --disable-autoexec --python-exit-code 1 -P tools/tanmono/study.py -- "$out"
python3 tools/tanmono/cut.py "$out"
OPENBLAS_NUM_THREADS=1 python3 tools/tanmono/drape.py "$out" --fit-crown
blender -b "$out/base.blend" -t 4 --disable-autoexec --python-exit-code 1 -P tools/tanmono/wear.py -- "$out"
python3 tools/tanmono/layout.py "$out"
