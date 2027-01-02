"""Bake the offline Motion Lab catalog using checked local archives and clips."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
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


def checked(data: bytes, expected: str, label: str) -> bytes:
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f"Source checksum mismatch for {label}")
    return data


def unpack(catalog, clips, paths, work):
    sources = {name: catalog["sources"][name] for name in sorted({clip["source"] for clip in clips})}
    with ExitStack() as stack:
        archives = {}
        for name, source in sources.items():
            if Path(name).name != name or name in {".", ".."}:
                raise ValueError(f"Expected a plain filename: {name}")
            kind = source["kind"]
            if "archive" in source or kind == "ACCAD":
                key = source.get("archive", "accad")
                if key not in archives:
                    path = paths[key]
                    expected = catalog.get("archives", {}).get(key, {}).get("sha256")
                    if expected:
                        with path.open("rb") as stream:
                            if hashlib.file_digest(stream, "sha256").hexdigest() != expected:
                                raise ValueError(f"Archive checksum mismatch for {key}")
                    archives[key] = stack.enter_context(ZipFile(path))
                member = source.get("member", name)
                data = archives[key].read(member)
            else:
                data = paths[kind].read_bytes()
            (work / name).write_bytes(checked(data, source["sha256"], name))


def bake(work, clip, source):
    name = clip["id"]
    profile = source.get("profile") or PROFILES[source["kind"]]
    command = ["blender", "-b", "-t", "1", "--factory-startup", "--disable-autoexec",
               "--python-exit-code", "1", "-P", "tools/motion/retarget.py", "--",
               str(work / clip["source"]), "--name", name, "--profile", profile,
               "--planar", "lock", "--alignment", "direction", "--out", str(work / name)]
    if clip.get("neutral_static_wrists", False):
        command.append("--neutral-static-wrists")
    if source.get("finger_tracks", False):
        command.append("--fingers")
    if "crop" in clip:
        command.extend(["--crop", *map(str, clip["crop"])])
    if "action" in clip:
        command.extend(["--action", clip["action"]])
    if clip["loop"]:
        command.append("--loop")
    if clip.get("root_yaw", "keep" if name == "Female1Turn" else "extract") == "keep":
        command.extend(["--root-yaw", "keep"])
    if clip.get("study"):
        command.append("--trajectory")
    if not clip.get("wrist"):
        command.append("--animation-only")
    log = work / f"{name}.log"
    try:
        with log.open("w") as stream:
            subprocess.run(command, cwd=PROJECT, stdout=stream, stderr=subprocess.STDOUT, check=True)
            if clip.get("wrist"):
                subprocess.run(["blender", "-b", "-t", "1", "--disable-autoexec",
                                str(work / name / f"{name}.blend"), "--python-exit-code", "1",
                                "-P", "tools/humanoid_study/wrist_guard.py", "--",
                                "--metadata", str(work / name / f"{name}.json"),
                                "--name", name, "--out", str(work / f"{name}-wrist")],
                               cwd=PROJECT, stdout=stream, stderr=subprocess.STDOUT, check=True)
    except subprocess.CalledProcessError as error:
        raise RuntimeError(f"Cannot bake {name}\n{log.read_text()[-3000:]}") from error
    print(f"Baked {name}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--accad", type=Path, required=True, help="Official Female1_bvh.zip")
    parser.add_argument("--kaykit", type=Path, required=True, help="Reviewed Knight.glb")
    parser.add_argument("--quaternius", type=Path, required=True, help="Reviewed Walk_forwards.fbx")
    parser.add_argument("--archive", action="append", default=[], metavar="ID=ZIP",
                        help="Local free archive for a catalog ID (repeat for multiple archives).")
    parser.add_argument("--work", type=Path, help="Keep logs and intermediate exports in a new folder.")
    parser.add_argument("--jobs", type=int, choices=range(1, 9), default=3)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    paths = {"accad": args.accad, "KayKit": args.kaykit, "Quaternius": args.quaternius}
    catalog = json.loads(CATALOG.read_text())
    for arg in args.archive:
        key, equal, path = arg.partition("=")
        if not equal or key in paths or key not in catalog.get("archives", {}):
            parser.error(f"Unknown or duplicate catalog archive: {arg}")
        paths[key] = Path(path)
    clips = [clip for clip in catalog["clips"] if not clip.get("game_resource") and clip["source"] != "Actions.glb"]
    needed = {catalog["sources"][clip["source"]]["archive"] for clip in clips
              if "archive" in catalog["sources"][clip["source"]]}
    if needed - paths.keys():
        parser.error("Supply local archives for "+", ".join(sorted(needed - paths.keys())))
    with ExitStack() as stack:
        if args.work:
            work = args.work.resolve()
            work.mkdir(parents=True, exist_ok=False)
        else:
            work = Path(stack.enter_context(TemporaryDirectory(prefix="motion-lab-")))
        unpack(catalog, clips, paths, work)
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            jobs = [pool.submit(bake, work, clip, catalog["sources"][clip["source"]]) for clip in clips]
            for job in jobs:
                job.result()
        subprocess.run(["godot", "--headless", "--script", "tools/motion/pack_lab.gd", "--",
                        str(work), str(args.output.resolve())], cwd=PROJECT, check=True)


if __name__ == "__main__":
    main()
