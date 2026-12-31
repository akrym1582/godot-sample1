"""Generate a disposable canonical Traveler variant from a verified Traveler GLB."""
import argparse
import json
from pathlib import Path
import struct


ROOT = Path(__file__).resolve().parents[2]
MAP = ROOT/"tools/motion/profiles/traveler.json"


def read_glb(path):
    data = path.read_bytes()
    magic, version,total = struct.unpack_from("<4sII",data)
    size, kind = struct.unpack_from("<I4s",data,12)
    if (magic,version,total,kind) != (b"glTF",2,len(data),b"JSON"):
        raise ValueError("Expected a glTF 2 GLB.")
    end = 20+size
    length,kind = struct.unpack_from("<I4s",data,end)
    if kind != b"BIN\0" or end+8+length != total:
        raise ValueError("Expected one local GLB binary chunk.")
    return json.loads(data[20:end]),bytearray(data[end+8:])


def write_glb(path, doc, binary):
    metadata = json.dumps(doc,separators=(",",":"),allow_nan=False).encode()
    metadata += b" "*(-len(metadata)%4)
    path.write_bytes(struct.pack("<4sIII4s",b"glTF",2,28+len(metadata)+len(binary),
                                 len(metadata),b"JSON")+metadata
                     +struct.pack("<I4s",len(binary),b"BIN\0")+binary)


def canonicalize(source, dest, body_profile):
    doc, binary = read_glb(source)
    skin, = doc["skins"]
    joints = skin["joints"]
    nodes = doc["nodes"]
    names = {nodes[j]["name"]:j for j in joints}
    if len(joints)!=80 or len(names)!=80 or body_profile.keys()-names.keys() or "Root" in names:
        raise ValueError("Expected the original Traveler 80 joints and body names.")
    for source_name, semantic in body_profile.items():
        if semantic in names and semantic!=source_name:
            raise ValueError(f"Target name collision: {semantic}")
        nodes[names[source_name]]["name"] = semantic

    # Root has no weights. Append one inverse bind instead of shifting the
    # 80 existing skin slots, vertex JOINTS_n values or animation channels.
    pelvis = names["Pelvis"]
    root = len(nodes)
    nodes.append({"name":"Root","children":[pelvis]})
    links = [n["children"] for n in nodes[:-1] if pelvis in n.get("children",[])]
    links.extend(scene["nodes"] for scene in doc["scenes"] if pelvis in scene["nodes"])
    if len(links)!=1:
        raise ValueError("Expected a single parent or scene root for Pelvis.")
    links[0][links[0].index(pelvis)] = root
    joints.append(root)
    skin["skeleton"] = root

    old = doc["accessors"][skin["inverseBindMatrices"]]
    view = doc["bufferViews"][old["bufferView"]]
    if (old["type"],old["componentType"],old["count"],view["buffer"]) != ("MAT4",5126,80,0)             or "sparse" in old or view.get("byteStride",64)!=64:
        raise ValueError("Expected the original contiguous MAT4 inverse bind table.")
    offset = view.get("byteOffset",0)+old.get("byteOffset",0)
    matrices = bytes(binary[offset:offset+80*64])
    identity = struct.pack("<16f",*(1. if i%5==0 else 0. for i in range(16)))
    base = len(binary)
    binary.extend(matrices+identity)
    doc["buffers"][0]["byteLength"] = len(binary)
    new_view = len(doc["bufferViews"])
    doc["bufferViews"].append({"buffer":0,"byteOffset":base,"byteLength":len(matrices)+64})
    skin["inverseBindMatrices"] = len(doc["accessors"])
    doc["accessors"].append({"bufferView":new_view,"componentType":5126,"type":"MAT4","count":81})
    write_glb(dest,doc,binary)
    print("Canonical study",dest,"81 joints; geometry and original inverse binds unchanged")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--clip",type=Path,action="append",default=[],help="Optional #35 output GLB")
    args = parser.parse_args()
    profile = json.loads(MAP.read_text())
    if profile["schema"]!="islandlife.humanoid/1":
        raise ValueError("Unknown motion profile version.")
    mapping = {legacy:semantic for semantic,legacy in profile["bones"].items()}
    sources = [ROOT/"avatar"/filename for filename in ("Traveler.glb","TravelFar.glb","Actions.glb")]
    sources.extend(args.clip)
    output = args.out.resolve()
    if output.is_relative_to(ROOT) and not output.is_relative_to(ROOT/"build"):
        raise ValueError("Use a new path outside the project or inside ignored build/.")
    if len({p.name for p in sources})!=len(sources):
        raise ValueError("Input basenames must be unique.")
    output.mkdir(parents=True,exist_ok=False)
    if output.is_relative_to(ROOT/"build"):
        (ROOT/"build/.gdignore").touch()
    for source in sources:
        canonicalize(source,output/source.name,mapping)


if __name__=="__main__":
    main()
