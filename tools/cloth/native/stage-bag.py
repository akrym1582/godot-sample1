"""Prepare the ordinary D trial from a scratch copy of the checkout."""
import argparse
import copy
from hashlib import file_digest
import json
from pathlib import Path
import re
import shutil
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("project", type=Path)
parser.add_argument("native", type=Path)
parser.add_argument("master_export", type=Path, help="Verified export of the editable Traveler master.")
parser.add_argument("--pc-only", action="store_true", help="Stage only the Linux extension.")
args = parser.parse_args()
project = args.project.resolve()

def read(path):
    return json.loads((project / path).read_text())

def write(path, data):
    (project / path).write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")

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

# The master uses the existing bind names and maps. Pack the new bodies
# before the native project profile is enabled.
panel = project / "panel"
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
write("panel/master.json", source_record)
bag = json.loads((export / "tailored-d.json").read_text())
if bag.get("version") != 1 or len(bag.get("panels", [])) != 2 or not bag.get("cut_revision"):
    raise ValueError("Tailored D needs both edited sleeve panels.")
shutil.copyfile(export / "tailored-d.json", panel / "bag.json")

manifest = read("motion_lab/models.json")
entry = copy.deepcopy(next(model for model in manifest["models"] if model["id"] == "traveler-woven-shaped"))
entry.update(id="traveler-pocket-d", label="Traveler", native_bag=True,
             near="res://panel/bodies/Traveler.scn", far="res://panel/bodies/TravelFar.scn")
manifest.update(default=entry["id"], models=[entry])
write("motion_lab/models.json", manifest)

assets = project / "avatar/cloth"
for name in ("soft-study", "sleeve-study", "inertial-study", "woven-sleeve", "continuous-study"):
    (assets / f"traveler-{name}.json").unlink()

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

config = project / "export_presets.cfg"
original = config.read_text().split("[preset.2]", 1)[0]
original = original.replace('include_filter="', 'include_filter="panel/bag.json,panel/master.json,panel/THIRD_PARTY.txt,')
unused = ("art/*", "tools/cloth/*", "panel/linux/*",
          "avatar/humanoid/Traveler.scn", "avatar/humanoid/TravelFar.scn",
          "tools/single_humanoid/master_runtime.gd", "tools/single_humanoid/tailored_view.gd",
          "tools/single_humanoid/portrait.gd", "tools/single_humanoid/reel.gd")
original = original.replace('exclude_filter="', 'exclude_filter="' + ",".join(unused) + ",")
original = original.replace('org.islandlife.prototype"', 'org.islandlife.motiontrial"')
original = original.replace('org.islandlife.ci"', 'org.islandlife.motiontrial.ci"')
original = original.replace('package/name="IslandLife"', 'package/name="IslandLife Motion Trial"')
original = original.replace("package/signed=true", "package/signed=false")
original = re.sub(r"^version/code=.*", "version/code=35", original, flags=re.M)
original = re.sub(r"^version/name=.*", 'version/name="0.34"', original, flags=re.M)
config.write_text(original)
