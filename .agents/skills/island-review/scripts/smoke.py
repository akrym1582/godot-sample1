"""python .agents/skills/island-review/scripts/smoke.py [blender-executable]"""
from pathlib import Path
import hashlib
import json
import struct
import subprocess
import sys
import tempfile

cmd = [sys.argv[1] if len(sys.argv)>1 else "blender", "-b", "--factory-startup",
       "--disable-autoexec", "--python-exit-code", "1", "-P", str(Path(__file__).with_name("study.py")), "--"]


def run(folder,*args,fail=False):
    process = subprocess.run(cmd+["--out",str(folder),*args],capture_output=True,text=True)
    if fail:
        assert process.returncode and "must be in" in process.stderr+process.stdout
        return
    if process.returncode:
        raise RuntimeError(process.stdout+process.stderr)
    return json.loads((folder/"report.json").read_text(encoding="utf8"))


def check_sheet(folder, full=False):
    names = {"front", "side", "back", "three_views"}
    if full:
        names.update({"quarter", "detail-front", "detail-quarter", "detail-side"})
    assert {p.stem for p in folder.glob("*.png")} == names
    for name in names:
        image = (folder / (name + ".png")).read_bytes()
        assert image.startswith(b"\x89PNG\r\n\x1a\n")
        width = 1536 if name == "three_views" else 512
        assert struct.unpack(">II", image[16:24]) == (width, 512)


with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    for kind,extra in [("base",["--heads","6.5","--height","1.68"]),
                       ("yukata",["--jaw",".9","--nose",".85"]),
                       ("hakama",["--sleeve",".34"]),
                       ("haori",["--pair","Andon,Kimono","--pair","Haori,Obi"])]:
        out = root/kind
        report = run(out,"--outfit",kind,*extra)
        names = report["meshes"]
        assert names["Head"]["topology"]["islands"] == 1
        assert names["Head"]["topology"]["open_edges"] == 0
        assert all(v is not None for v in names["Head"]["midline_depth"].values())
        assert {"Head","Torso","Palm.L","Brow.R"} <= names.keys()
        assert ("Kimono" in names) == (kind!="base")
        assert ("Haori" in names) == (kind=="haori")
        assert ("Andon" in names) == (kind in ("haori","hakama"))
        assert all(not pair["face_pairs"] for pair in report["intersections"].values())
        assert (out/"study.blend").stat().st_size>0
        print(kind,report["triangles"],flush=True)
    source = out/"study.blend"
    digest = hashlib.sha256(source.read_bytes()).digest()
    baseline = run(root/"native", "--source", str(source), "--frame", "1",
                   "--three-views", "--clay", "--transparent")
    check_sheet(root/"native")
    assert baseline["meshes"] == report["meshes"]
    assert hashlib.sha256(source.read_bytes()).digest() == digest
    copy = run(root/"read","--source",str(out/"study.glb"),"--views")
    check_sheet(root/"read", full=True)
    assert copy["triangles"]==report["triangles"]
    run(root/"bad","--heads","nan",fail=True)
    frames = root/"sequence"
    subprocess.run(cmd+["--out",str(frames),"--source",str(out/"study.glb"),
                       "--frames","1","5","--three-views","--front-axis=+X"], check=True, stdout=subprocess.DEVNULL)
    for frame in [1,5]:
        path = frames/f"frame_{frame:04d}"/"report.json"
        sample = json.loads(path.read_text(encoding="utf8"))
        assert sample["frame"] == frame
        assert "midline_depth" not in sample["meshes"]["Head"]
        check_sheet(path.parent)
    print("PASS")
