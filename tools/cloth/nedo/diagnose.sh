#!/usr/bin/env bash
# Run the contact ablation after run.sh has built the pinned stand-alone core.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
driver=$(realpath "${1:?Provide the hybrid study drivers.json}")
cloth=$(realpath "${2:?Provide the corresponding cloth profile}")
out=$(realpath "${3:?Provide the run.sh output directory}")
replay="$out/replay"
weights="$out/upstream/project/addons/nedogodot/weights/nedo_2026-12-05.nedow"
for shape in still gentle; do
    scale=.15
    if [[ "$shape" == still ]]; then scale=0; fi
    fixture="$out/diagnostic-$shape.txt"
    python3 "$here/export_fixture.py" "$driver" "$cloth" "$fixture" --one-sleeve --motion-scale "$scale"
    for mode in off self body both; do
        "$replay" "$fixture" "$weights" 10 0 "$out/$shape-$mode.xyz" "$mode" 300 91 1 | tee "$out/$shape-$mode.log"
    done
done
for mode in off self body both; do
    "$replay" "$out/sleeves.txt" "$weights" 5 0 "$out/full-$mode.xyz" "$mode" 60 31 1 | tee "$out/full-$mode.log"
done
"$replay" "$out/sleeves.txt" "$weights" 10 0 "$out/full-300-both.xyz" both 300 151 1 | tee "$out/full-300-both.log"
