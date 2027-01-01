"""Prepare the checked-in standard Tailored D project for Godot."""
import argparse
from hashlib import file_digest
import json
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("project", type=Path)
parser.add_argument("native", type=Path)
parser.add_argument("master_export", type=Path, help="Verified export of the editable Traveler master.")
parser.add_argument("--pc-only", action="store_true", help="Stage only the Linux extension.")
args = parser.parse_args()
project = args.project.resolve()

def read(path):
    return json.loads((project / path).read_text())

export = args.master_export.resolve()
source_record = json.loads((export / "manifest.json").read_text())
expected_outputs = {"Traveler.glb", "TravelFar.glb", "Actions.glb", "tailored-d.json"}
if (source_record.get("schema") != "islandlife.traveler-master/1"
        or source_record.get("standard_bones") != 56
        or source_record.get("auxiliary_bones") != 35
        or set(source_record.get("outputs", {})) != expected_outputs):
    raise ValueError("Unexpected Traveler export contract.")
for name, digest in source_record["outputs"].items():
    with (export / name).open("rb") as asset:
        if file_digest(asset, "sha256").hexdigest() != digest:
            raise ValueError(f"Traveler export hash mismatch: {name}")

# The checkout declares one model. Prepare its generated assets outside Godot
# resource discovery, then replace the previous generated tree together.
manifest = read("motion_lab/models.json")
if (manifest.get("default") != "traveler-pocket-d" or len(manifest.get("models", [])) != 1
        or not manifest["models"][0].get("native_bag")):
    raise ValueError("Expected the standard Tailored D registry.")
install = project / "panel"
if install.exists() and (install.is_symlink() or not (install / "master.json").is_file()):
    raise ValueError("Refusing to replace an unmanaged panel directory.")
build = project / "build"
build.mkdir(exist_ok=True)
(build / ".gdignore").touch()
staging = TemporaryDirectory(prefix="panel-", dir=build)
panel = Path(staging.name) / "panel"
output = panel / "bodies"
output.mkdir(parents=True)
if not (project / ".godot/imported").is_dir():
    subprocess.run(["godot", "--headless", "--path", str(project), "--import"], check=True)
subprocess.run(["godot", "--headless", "--path", str(project), "--script",
                "tools/single_humanoid/pack_bodies.gd", "--", str(export), str(output)], check=True)
source_record["packed"] = {}
for name in ("Traveler.scn", "TravelFar.scn"):
    with (output / name).open("rb") as asset:
        source_record["packed"][name] = file_digest(asset, "sha256").hexdigest()
(panel / "master.json").write_text(json.dumps(source_record, ensure_ascii=False, separators=(",", ":")) + "\n")
bag = json.loads((export / "tailored-d.json").read_text())
if bag.get("version") != 1 or len(bag.get("panels", [])) != 2 or not bag.get("cut_revision"):
    raise ValueError("Tailored D needs both edited sleeve panels.")
shutil.copyfile(export / "tailored-d.json", panel / "bag.json")

for abi in (("linux",) if args.pc_only else ("arm64-v8a", "x86_64", "linux")):
    folder = panel / abi
    folder.mkdir()
    shutil.copyfile(args.native / abi / "libpanel.so", folder / "libpanel.so")
    assert (args.native / abi / "THIRD_PARTY.txt").read_bytes() == (
        args.native / "linux/THIRD_PARTY.txt"
    ).read_bytes()
shutil.copyfile(args.native / "linux/THIRD_PARTY.txt", panel / "THIRD_PARTY.txt")
(panel / "sleeve.gdextension").write_text("""[configuration]
entry_symbol = "sleeve_init"
compatibility_minimum = "4.8"
[libraries]
linux.debug.x86_64 = "res://panel/linux/libpanel.so"
android.debug.arm64 = "res://panel/arm64-v8a/libpanel.so"
android.debug.x86_64 = "res://panel/x86_64/libpanel.so"
""")

old = Path(staging.name) / "previous"
if install.exists():
    install.rename(old)
try:
    panel.rename(install)
except OSError:
    if old.exists():
        old.rename(install)
    raise
staging.cleanup()
subprocess.run(["godot", "--headless", "--path", str(project), "--import"], check=True)
