#!/usr/bin/env bash
# Gate the handoff from the editable Blender master to the packaged bodies.
set -euo pipefail
export_dir=$(realpath "${1:-art/game-master}")
python3 - "$export_dir" <<'PY'
import hashlib
import json
from pathlib import Path
import sys

export = Path(sys.argv[1])
record = json.loads((export / "manifest.json").read_text())
master = Path("art") / record["source"]
with master.open("rb") as source:
    if hashlib.file_digest(source, "sha256").hexdigest() != record["source_sha256"]:
        raise ValueError("Editable Blender master and staged export disagree")
print("PASS editable Blender master SHA-256")
PY
