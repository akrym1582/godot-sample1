"""Bake the verified offline Motion Lab catalog using Blender 4.3.2 and Godot."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile

PROJECT = Path(__file__).resolve().parents[2]
CATALOG = PROJECT / "motion_lab/catalog.json"
PROFILES = {
    "ACCAD": "tools/humanoid_study/accad-female1-v1.json",
    "KayKit": "kaykit-adventurers-v1",
    "Quaternius": "kinemiq-v1",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--accad", type=Path, required=True, help="Official Female1_bvh.zip")
    parser.add_argument("--kaykit", type=Path, required=True, help="Reviewed Knight.glb")
    parser.add_argument("--quaternius", type=Path, required=True, help="Reviewed Walk_forwards.fbx")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    catalog = json.loads(CATALOG.read_text())
    with TemporaryDirectory(prefix="motion-lab-") as folder:
        work = Path(folder)
        revised = [clip for clip in catalog["clips"]
                   if not clip.get("game_resource") and clip["source"] != "Actions.glb"]
        with ZipFile(args.accad) as archive:
            for name in {clip["source"] for clip in revised}:
                source = catalog["sources"][name]
                if source["kind"] == "ACCAD":
                    data = archive.read(name)
                    (work / name).write_bytes(data)
                else:
                    path = args.kaykit if source["kind"] == "KayKit" else args.quaternius
                    data = path.read_bytes()
                    (work / name).write_bytes(data)
                if hashlib.sha256(data).hexdigest() != source["sha256"]:
                    raise ValueError(f"Source checksum mismatch for {name}")

        def bake(clip):
            name = clip["id"]
            kind = catalog["sources"][clip["source"]]["kind"]
            command = ["blender", "-b", "--factory-startup", "--disable-autoexec",
                       "--python-exit-code", "1", "-P", "tools/motion/retarget.py", "--",
                       str(work / clip["source"]), "--name", name, "--profile", PROFILES[kind],
                       "--planar", "lock", "--alignment", "direction", "--out", str(work / name)]
            if "crop" in clip:
                command.extend(["--crop", *map(str, clip["crop"])])
            if "action" in clip:
                command.extend(["--action", clip["action"]])
            if clip["loop"]:
                command.append("--loop")
            if name == "Female1Turn":
                command.extend(["--root-yaw", "keep"])
            subprocess.run(command, cwd=PROJECT, check=True)
            if clip.get("wrist"):
                subprocess.run(["blender", "-b", "--disable-autoexec",
                                str(work / name / f"{name}.blend"), "--python-exit-code", "1",
                                "-P", "tools/humanoid_study/wrist_guard.py", "--",
                                "--metadata", str(work / name / f"{name}.json"),
                                "--name", name, "--out", str(work / f"{name}-wrist")],
                               cwd=PROJECT, check=True)
            return name

        with ThreadPoolExecutor(max_workers=2) as pool:
            list(pool.map(bake, revised))
        subprocess.run(["godot", "--headless", "--script", "tools/motion/pack_lab.gd", "--",
                        str(work), str(args.output.resolve())], cwd=PROJECT, check=True)


if __name__ == "__main__":
    main()
