#!/usr/bin/env bash
# Exercise the proposed Java branch without modifying the source checkout.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
cp "${1:?provide Godot 4.8-stable GLSurfaceView.java}" "$work/GLSurfaceView.java"
cd "$work"
echo '15d56bda1cf68e72bb3b48f8e2b0cd6a57dfab9832a674a6f2b4ce82b2f44dbb  GLSurfaceView.java' | sha256sum -c -
patch --fuzz=0 GLSurfaceView.java < "$here/stale.patch"
python3 "$here/cases.py"
java SwapCases.java
