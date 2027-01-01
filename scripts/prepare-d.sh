#!/usr/bin/env bash
# Generate the assets for the standard checkout without changing source or export presets.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
mode=${1:-linux}
native=${2:-}
case "$mode" in
  linux) abis=(linux); options=(--pc-only);;
  android) abis=(linux arm64-v8a x86_64); options=();;
  *) echo 'Usage: bash scripts/prepare-d.sh [linux|android] [prebuilt-native-directory]' >&2; exit 2;;
esac
if [[ -z "$native" ]]; then
  native="${XDG_CACHE_HOME:-$HOME/.cache}/islandlife/native"
  mkdir -p "$native"
  if ! python3 -m SCons --version 2>/dev/null | grep -q 'v4.9.1'; then
    python3 -m venv "$native/build-env"
    source "$native/build-env/bin/activate"
    echo 'scons==4.9.1 --hash=sha256:d2db1a22eb6039e97cbbb0106f18f435af033d0aad190299c9688378e2810a5e' > "$native/scons.txt"
    python3 -m pip install --only-binary=:all: --require-hashes -r "$native/scons.txt"
  fi
  for abi in "${abis[@]}"; do
    bash tools/cloth/native/build-panel.sh "$abi" "$native"
  done
fi
bash tools/cloth/native/check-master-export.sh
python3 tools/cloth/native/stage-bag.py . "$native" art/game-master "${options[@]}"
