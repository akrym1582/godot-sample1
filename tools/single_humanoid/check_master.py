"""Compare a master round trip with its pinned canonical seed."""
from pathlib import Path
import sys

from build import accessor, np
from prepare import read_glb


def skin_contract(doc,binary):
    skin, = doc["skins"]
    node_names = [node["name"] for node in doc["nodes"]]
    joints = [node_names[i] for i in skin["joints"]]
    parents = {node_names[k]: node["name"] for node in doc["nodes"] for k in node.get("children",[])}
    outside = set(parents.get(joint) for joint in joints) - set(joints) - {None}
    for wrapper in outside:
        # The separate Actions seed has a transform-free Armature wrapper.
        # The staged motion library can omit it without changing the bind.
        node = doc["nodes"][node_names.index(wrapper)]
        assert set(node) == {"name","children"}, node
    poses = {node["name"]: {key: value for key, value in node.items() if key != "children"}
             for node in doc["nodes"] if node["name"] in joints}
    return (joints, [parents.get(joint) if parents.get(joint) in joints else None for joint in joints], poses,
            accessor(doc,binary,skin["inverseBindMatrices"]))


def geometry(doc,binary):
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        mesh = doc["meshes"][node["mesh"]]
        part, = mesh["primitives"]
        values = {name: accessor(doc,binary,i) for name,i in part["attributes"].items()}
        values["triangles"] = accessor(doc,binary,part["indices"])
        if "targets" in part:
            assert mesh["extras"]["targetNames"] == ["Blink"]
            values["Blink"] = accessor(doc,binary,part["targets"][0]["POSITION"])
        yield node["name"],values


def animations(doc,binary):
    for clip in doc["animations"]:
        for track in clip["channels"]:
            target = track["target"]
            sampler = clip["samplers"][track["sampler"]]
            name = doc["nodes"][target["node"]]["name"]
            yield ((clip["name"],name,target["path"]),
                   (accessor(doc,binary,sampler["input"]),accessor(doc,binary,sampler["output"])))


def main():
    src, dst = map(Path,sys.argv[1:])
    for name in ("Traveler.glb","TravelFar.glb","Actions.glb"):
        before, after = (read_glb(path/name) for path in (src,dst))
        a,b = skin_contract(*before), skin_contract(*after)
        assert a[:3]==b[:3] and np.array_equal(a[3],b[3])
        if name=="Actions.glb":
            first,last = dict(animations(*before)),dict(animations(*after))
            assert first.keys()==last.keys()
            error = max(float(np.max(abs(keys-last[k][1]))) for k, (_,keys) in first.items())
            assert all(np.array_equal(s[0],last[k][0]) for k,s in first.items())
            assert error < .000004, error
            print(name, len(first), "animation channels; largest component error", error)
            continue
        first,last = dict(geometry(*before)),dict(geometry(*after))
        assert first.keys()==last.keys()
        for part in first:
            assert first[part].keys()==last[part].keys()
            for key, values in first[part].items():
                rebuilt = last[part][key]
                epsilon = .00000013 if key == "Blink" else 0.
                assert np.allclose(values,rebuilt,rtol=0.,atol=epsilon), (name,part,key)
            print(name,part,len(first[part]["POSITION"]),"stable vertex IDs, weights and paint")
    print("PASS locked content matches the canonical seed before and after Blender")


if __name__=="__main__":
    main()
