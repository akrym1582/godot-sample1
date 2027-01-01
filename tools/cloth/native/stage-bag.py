"""Prepare the ordinary D trial from a scratch copy of the checkout."""
import argparse
import copy
import json
from pathlib import Path
import re
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("project", type=Path)
parser.add_argument("native", type=Path)
args = parser.parse_args()
project = args.project.resolve()

def read(path):
    return json.loads((project / path).read_text())

def write(path, data):
    (project / path).write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")

manifest = read("motion_lab/models.json")
entry = copy.deepcopy(next(model for model in manifest["models"] if model["id"] == "traveler-woven-shaped"))
entry.update(id="traveler-pocket-d", label="Traveler", native_bag=True)
manifest.update(default=entry["id"], models=[entry])
write("motion_lab/models.json", manifest)

panel = project / "panel"
panel.mkdir()
source = read("avatar/cloth/traveler-continuous-study.json")
bag = read("art/cloth/pocket.json")
for lod in ("near", "far"):
    bag["panels"][0]["cut"][lod] = source["panels"][0]["cut"][lod]
bag["far_rebind"] = read("art/cloth/pocket-oriented.json")
write("panel/bag.json", bag)
assets = project / "avatar/cloth"
for name in ("soft-study", "sleeve-study", "inertial-study", "woven-sleeve", "continuous-study"):
    (assets / f"traveler-{name}.json").unlink()

for abi in ("arm64-v8a", "x86_64", "linux"):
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
original = original.replace('include_filter="', 'include_filter="panel/bag.json,panel/THIRD_PARTY.txt,')
original = original.replace('exclude_filter="', 'exclude_filter="art/*,tools/cloth/*,panel/linux/*,')
original = original.replace('org.islandlife.prototype"', 'org.islandlife.motiontrial"')
original = original.replace('org.islandlife.ci"', 'org.islandlife.motiontrial.ci"')
original = original.replace('package/name="IslandLife"', 'package/name="IslandLife Motion Trial"')
original = original.replace("package/signed=true", "package/signed=false")
original = re.sub(r"^version/code=.*", "version/code=35", original, flags=re.M)
original = re.sub(r"^version/name=.*", 'version/name="0.34"', original, flags=re.M)
config.write_text(original)
