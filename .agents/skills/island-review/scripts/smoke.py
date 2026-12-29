"""python .agents/skills/island-review/scripts/smoke.py [blender-executable]"""
from pathlib import Path
import json
import subprocess
import sys
import tempfile

cmd = [sys.argv[1] if len(sys.argv)>1 else "blender", "-b", "--factory-startup",
       "--python-exit-code", "1", "-P", str(Path(__file__).with_name("study.py")), "--"]


def run(folder,*args,fail=False):
    process = subprocess.run(cmd+["--out",str(folder),*args],capture_output=True,text=True)
    if fail:
        assert process.returncode and "must be in" in process.stderr+process.stdout
        return
    if process.returncode:
        raise RuntimeError(process.stdout+process.stderr)
    return json.loads((folder/"report.json").read_text(encoding="utf8"))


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
    copy = run(root/"read","--source",str(out/"study.glb"))
    assert copy["triangles"]==report["triangles"]
    run(root/"bad","--heads","nan",fail=True)
    frames = root/"sequence"
    subprocess.run(cmd+["--out",str(frames),"--source",str(out/"study.glb"),
                       "--frames","1","5"], check=True, stdout=subprocess.DEVNULL)
    for frame in [1,5]:
        path = frames/f"frame_{frame:04d}"/"report.json"
        assert json.loads(path.read_text(encoding="utf8"))["frame"] == frame
    print("PASS")
