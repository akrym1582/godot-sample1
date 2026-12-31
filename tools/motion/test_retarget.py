"""Run the importer and the Godot preview entry point on a generated BVH."""

import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]


def fixture(path, with_head=True):
    # Different names, lengths, segment angles and coordinate system from
    # Traveler. BVH Y-up/-Z-forward. Root advances and turns across the clip.
    joints = []
    def node(name, offset, children=()):
        return name,offset,children

    def limb(side, x):
        return [
            node(side+"Arm",(x*14,16,0),[node(side+"ForeArm",(x*20,-7,4),
                [node(side+"Hand",(x*18,-3,2))])]),
            node(side+"UpLeg",(x*8,-4,0),[node(side+"Leg",(x*2,-36,-6),
                [node(side+"Foot",(x*1,-35,5))])]),
        ]

    left,right = limb("Left",1),limb("Right",-1)
    spine = node("Spine",(0,17,2),[
        node("Head" if with_head else "Unknown",(0,30,-2)),left[0],right[0]])
    tree = node("Root",(0,0,0),[node("Hips",(0,85,0),[spine,left[1],right[1]])])

    def hierarchy(item, depth=0):
        name,offset,children = item
        joints.append(name)
        pad = "  "*depth
        kind = "JOINT" if depth else "ROOT"
        result = [f"{pad}{kind} {name}",pad+"{",pad+"  OFFSET "+" ".join(map(str,offset))]
        result.append(pad+("  CHANNELS 3 Zrotation Xrotation Yrotation" if depth else
                           "  CHANNELS 6 Xposition Yposition Zposition Zrotation Xrotation Yrotation"))
        for child in children:
            result.extend(hierarchy(child,depth+1))
        if not children:
            result.extend([pad+"  End Site",pad+"  {",pad+"    OFFSET 0 5 -4",pad+"  }"])
        return result+[pad+"}"]

    lines = ["HIERARCHY",*hierarchy(tree),"MOTION","Frames: 5","Frame Time: 0.033333333"]
    for n in range(5):
        root = [0,2*n,-10*n,0,0,12*n]
        rot = [angle for joint in joints[1:] for angle in
               ((9*n,8*n,0) if joint=="LeftForeArm" else (0,0,0))]
        lines.append(" ".join(map(str,root+rot)))
    path.write_text("\n".join(lines)+"\n")


def document(path):
    raw = path.read_bytes()
    return json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender",default="blender")
    parser.add_argument("--godot",default="godot")
    args = parser.parse_args()
    target = ROOT/"avatar/TravelFar.glb"
    before = hashlib.sha256(target.read_bytes()).digest()
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        source = work/"differently_named.bvh"
        fixture(source)
        command = [args.blender,"-b","--factory-startup","--disable-autoexec",
                   "--python-exit-code","1","-P",str(ROOT/"tools/motion/retarget.py"),"--"]
        output = work/"converted"
        base = [str(source),"--forward=-Y","--trajectory","--planar","lock","--name","Fixture"]
        subprocess.run(command+base+["--out",str(output)],cwd=ROOT,check=True)
        report = json.loads((output/"Fixture.json").read_text())
        assert report["source_map"]["LeftLowerArm"] == "LeftForeArm"
        assert 0.005 < report["scale"] < 0.03
        assert report["frames"] == 9 and len(report["exported_bones"]) == 15
        assert report["local_rotation_seam_rad"] > 0.1
        assert report["pelvis_planar_seam_m"] < 1e-5
        assert report["pelvis_planar_excursion_m"] < 1e-5
        assert report["max_joint_length_error_m"] < 1e-5
        assert abs(report["removed_root_trajectory"][-1]["yaw_rad"]) > 0.6
        glb = output/"Fixture.glb"
        doc = document(glb)
        assert "meshes" not in doc and len(doc["skins"][0]["joints"]) == 80
        channels = doc["animations"][0]["channels"]
        assert len(channels) == 16
        assert [doc["nodes"][c["target"]["node"]]["name"] for c in channels
                if c["target"]["path"]=="translation"] == ["Pelvis"]
        subprocess.run([args.godot,"--headless","--path",str(ROOT),"--script","tools/motion/preview.gd",
                        "--",f"--clip={glb}"],cwd=ROOT,check=True)
        for name, options, expected in [
            ("swapped",["--forward=+Y"],"left/right inconsistent"),
            ("missing",[],"Required bone missing: Head"),
            ("ambiguous",["--profile",str(work/"ambiguous.json")],"Ambiguous Hips"),
        ]:
            if name=="missing":
                fixture(source,with_head=False)
            else:
                fixture(source)
            profile = json.loads((ROOT/"tools/motion/profiles/common.json").read_text())
            profile["bones"]["Hips"] = ["Hips","Root"]
            (work/"ambiguous.json").write_text(json.dumps(profile))
            result = subprocess.run(command+base+options+["--out",str(work/name)],cwd=ROOT,
                                    text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
            assert result.returncode and expected in result.stdout,result.stdout
            assert not (work/name).exists()
            print("PASS rejected",name)
    assert hashlib.sha256(target.read_bytes()).digest() == before
    print("PASS BVH conversion, source validation, target integrity and Godot sampling")


if __name__ == "__main__":
    run()
