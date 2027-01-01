#!/usr/bin/env bash
# Build an isolated tailoring comparison from the editable character source.
set -euo pipefail
out=$(realpath -m "${1:?Supply a new study directory}")
source_blend=$(realpath "${2:-art/Traveler.blend}")
mkdir "$out"
mkdir "$out/reference" "$out/cut"
blender -b "$source_blend" -t 4 --disable-autoexec --python-exit-code 1 \
  -P tools/tanmono/study.py -- "$out"
ln -s ../form.npz "$out/reference/form.npz"
ln -s ../form.npz "$out/cut/form.npz"
python3 tools/tanmono/cut.py "$out/reference" --cuff-takein .07
python3 tools/tanmono/cut.py "$out/cut" --cuff-takein .07 --outer-cut
for fit in reference cut; do
  OPENBLAS_NUM_THREADS=1 python3 tools/tanmono/drape.py "$out/$fit" --fit-crown
done
blender -b --factory-startup --disable-autoexec -t 2 --python-exit-code 1 \
  -P tools/tanmono/check-outer.py -- "$out" | tee "$out/check.log"
blender -b "$out/base.blend" -t 4 --disable-autoexec --python-exit-code 1 \
  -P tools/tanmono/review-outer.py -- "$out"
python3 tools/tanmono/outer-report.py "$out"
