#!/usr/bin/env bash
# The pinned dependency and its weights stay outside the game checkout.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
driver=$(realpath "${1:?Provide the hybrid study drivers.json}")
cloth=$(realpath "${2:?Provide the corresponding panel/bag.json}")
out=$(realpath -m "${3:?Provide a new output directory}")
mkdir -p "$out/upstream"
pin=174fce00f3ac2a2a6d6d58c1b5ad6a92991e0c44
curl --fail --silent --show-error --location "https://codeload.github.com/pmorken/nedogodot/tar.gz/$pin" |
    tar --extract --gzip --file=- --strip-components=1 --directory="$out/upstream"
cd "$out/upstream"
g++ -O2 -std=c++17 -pthread -Isrc/core src/core/*.cpp "$here/replay.cpp" -o "$out/replay"
weights=project/addons/nedogodot/weights/nedo_2026-12-05.nedow
actual=$(sha256sum "$weights")
expected=$(cat "$here/checkpoint.sha256")
test "${actual%% *}" = "$expected"
for garment in sleeves hakama; do
    python3 "$here/export_fixture.py" "$driver" "$cloth" "$out/$garment.txt" --region "$garment"
    "$out/replay" "$out/$garment.txt" "$weights" 2 0 "$out/$garment-2.xyz"
done
"$out/replay" "$out/sleeves.txt" "$weights" 5 1 "$out/sleeves-5.xyz"
