"""Generate a rest-preserving single Traveler rig using the official profile."""

import argparse
import hashlib
import json
from pathlib import Path
import sys

import mouth
import numpy as np
from scipy.spatial.transform import Rotation

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"tools/humanoid_study"))
from prepare import read_glb, write_glb

BODY = json.loads((ROOT/"tools/motion/profiles/traveler.json").read_text())["bones"]
EXTRAS = {
    "Root": (0.,0.,0.), "Chest": (-.012,1.310,0.), "UpperChest": (-.009,1.410,0.),
    "Neck": (-.006,1.480,0.004), "LeftShoulder": (.040,1.407,.004),
    "RightShoulder": (-.057,1.414,-.004), "LeftToes": (.236,.045,.115),
    "RightToes": (-.198,.045,.126),
    # Fitted behind the existing iris patches. At modest gaze angles the
    # eyelid/morph perimeter is held by retaining Head weight at the rim.
    "LeftEye": (.0494,1.6101,.0633), "RightEye": (-.0282,1.6111,.0733),
    "Jaw": mouth.HINGE,
}
EYES = json.loads((ROOT/"tools/single_humanoid/eye_spans.json").read_text())
DTYPES = {5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}
WIDTH = {"SCALAR":1,"VEC3":3,"VEC4":4,"MAT4":16}


def transform(node):
    if "matrix" in node:
        return np.array(node["matrix"],dtype=float).reshape(4,4).T
    matrix = np.eye(4)
    matrix[:3,:3] = Rotation.from_quat(node.get("rotation",[0,0,0,1])).as_matrix()*node.get("scale",[1,1,1])
    matrix[:3,3] = node.get("translation",[0,0,0])
    return matrix


def global_rests(nodes, parents):
    result = {}
    def resolve(i):
        if i not in result:
            result[i] = (resolve(parents[i]) if i in parents else np.eye(4))@transform(nodes[i])
        return result[i]
    for i in range(len(nodes)):
        resolve(i)
    return result


def accessor(doc, binary, index):
    a = doc["accessors"][index]
    v = doc["bufferViews"][a["bufferView"]]
    dtype = np.dtype(DTYPES[a["componentType"]])
    width = WIDTH[a["type"]]
    return np.ndarray((a["count"],width),dtype,binary,v.get("byteOffset",0)+a.get("byteOffset",0),
                      strides=(v.get("byteStride",width*dtype.itemsize),dtype.itemsize))


def append(doc, binary, entries, kind):
    entries = np.asarray(entries,dtype="<f4").reshape(-1,WIDTH[kind])
    offset = len(binary)
    payload = entries.tobytes()
    binary.extend(payload)
    view = len(doc["bufferViews"])
    doc["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(payload)})
    index = len(doc["accessors"])
    doc["accessors"].append({"bufferView":view,"componentType":5126,"type":kind,"count":len(entries)})
    return index


def smooth(lo,hi,values):
    t = np.clip((values-lo)/(hi-lo),0,1)
    return t*t*(3-2*t)


def redistribute(doc, binary, original_slots, slots, eye_spans):
    counts = {k:0 for k in EXTRAS if k!="Root"}
    for node in doc["nodes"]:
        if node.get("name") not in ("Silk","Skin","Blink") or "mesh" not in node:
            continue
        for primitive in doc["meshes"][node["mesh"]]["primitives"]:
            a = primitive["attributes"]
            position = accessor(doc,binary,a["POSITION"])
            x,y,z = position.T
            # Ascending torso bands transfer only the original Spine weight.
            # Same skinning at neutral as each new bone is a child of Spine.
            chest = smooth(1.245,1.325,y)
            upper = smooth(1.335,1.425,y)
            neck = smooth(1.450,1.502,y)*(1.-smooth(.051,.088,np.abs(x+.01)))
            left = smooth(.050,.139,x)*(1.-smooth(.153,.184,x))*smooth(1.312,1.403,y)
            right = smooth(.050,.139,-x)*(1.-smooth(.158,.184,-x))*smooth(1.312,1.403,y)
            rules = [
                ("Spine","LeftShoulder",left*.8),("Spine","RightShoulder",right*.8),
                ("Spine","Neck",neck*.85),("Spine","UpperChest",upper*.9),
                ("Spine","Chest",chest*.9),
                ("FootL","LeftToes",smooth(.081,.156,z)*(1.-smooth(.075,.125,y))),
                ("FootR","RightToes",smooth(.091,.165,z)*(1.-smooth(.075,.125,y))),
            ]
            if node["name"]=="Blink":
                rules = []
                for eye in ("LeftEye","RightEye"):
                    mesh_id,start,size = eye_spans[eye]
                    if mesh_id!=node["mesh"] or start+size>len(position):
                        raise ValueError("Eye span does not identify this Blink mesh.")
                    section = position[start:start+size]
                    bounds = (section.max(axis=0)-section.min(axis=0))*.5
                    center = (section.max(axis=0)+section.min(axis=0))*.5
                    radial = np.linalg.norm((section[:,:2]-center[:2])/bounds[:2],axis=1)
                    influence = np.zeros(len(position))
                    influence[start:start+size] = .92*(1.-smooth(.58,1.,radial))
                    rules.append(("Head",eye,influence))
            j_views = [accessor(doc,binary,a[key]) for key in ("JOINTS_0","JOINTS_1") if key in a]
            w_views = [accessor(doc,binary,a[key]) for key in ("WEIGHTS_0","WEIGHTS_1") if key in a]
            indices = np.concatenate(j_views,axis=1)
            weights = np.concatenate(w_views,axis=1)
            for donor,new,fraction in rules:
                match = indices==original_slots[donor]
                eligible = (fraction>.005)&(np.sum(weights*match,axis=1)>.009)
                for vertex in np.flatnonzero(eligible):
                    free = np.flatnonzero(weights[vertex]<=1e-8)
                    if not len(free):
                        continue
                    mask = match[vertex]
                    moved = weights[vertex,mask]*fraction[vertex]
                    weights[vertex,mask] -= moved
                    indices[vertex,free[0]] = slots[new]
                    weights[vertex,free[0]] = moved.sum()
                    counts[new] += 1
            if np.max(np.abs(np.sum(weights,axis=1)-1.))>3e-5 or np.any(weights<0):
                raise ValueError("Skin weights are not normalized.")
            for k,(j,w) in enumerate(zip(j_views,w_views)):
                j[:,:] = indices[:,4*k:4*k+4]
                w[:,:] = weights[:,4*k:4*k+4]
    return counts


def canonical_basis(profile, name, positions, children):
    bases = {}
    def reference(key):
        if key not in bases:
            data = profile[key]
            local = np.array(data["basis"]).T
            bases[key] = reference(data["parent"])@local if data["parent"] else local
        return bases[key]
    basis = Rotation.from_matrix(reference(name)).as_matrix()
    target = children.get(name)
    if target:
        direction = positions[target]-positions[name]
        direction /= np.linalg.norm(direction)
        start = basis[:,1]
        cross = np.cross(start,direction)
        dot = np.clip(np.dot(start,direction),-1,1)
        if np.linalg.norm(cross)>1e-8:
            swing = Rotation.from_rotvec(cross/np.linalg.norm(cross)*np.arccos(dot)).as_matrix()
            basis = swing@basis
        elif dot<0:
            basis = Rotation.from_rotvec(basis[:,0]*np.pi).as_matrix()@basis
    return basis


def write_trs(node, matrix):
    node.pop("matrix",None)
    node.pop("scale",None)
    node["translation"] = matrix[:3,3].tolist()
    node["rotation"] = Rotation.from_matrix(matrix[:3,:3]).as_quat().tolist()


def bake(source,destination,profile):
    doc,binary = read_glb(source)
    recorded = EYES.get(source.name)
    if doc.get("meshes"):
        validate_body_source(source, doc, binary, recorded)
    skin, = doc["skins"]
    nodes = doc["nodes"]
    old_ids = skin["joints"].copy()
    if len(old_ids)!=80:
        raise ValueError("Expected 80 Traveler bind slots.")
    previous = {node[ "name"]: i for i,node in enumerate(nodes) if i in old_ids}
    parents = {child:i for i,node in enumerate(nodes) for child in node.get("children",[])}
    old = global_rests(nodes,parents)
    semantic = {old_name:new for new,old_name in BODY.items()}
    canonical = {semantic.get(name,name):i for name,i in previous.items()}
    old_slots = {nodes[index]["name"]:slot for slot,index in enumerate(old_ids)}
    positions = {name:old[i][:3,3] for name,i in canonical.items()}
    for name,point in EXTRAS.items():
        canonical[name] = len(nodes)
        positions[name] = np.array(point)
        nodes.append({"name":name})
    for name,i in canonical.items():
        nodes[i]["name"] = name
    new_parents = parents.copy()
    hip = previous["Pelvis"]
    root = canonical["Root"]
    if hip in parents:
        new_parents[root] = parents[hip]
    for name,i in canonical.items():
        if name in profile and profile[name]["parent"]:
            new_parents[i] = canonical[profile[name]["parent"]]
    for scene in doc["scenes"]:
        scene["nodes"] = [root if i==hip else i for i in scene["nodes"]]
    for node in nodes:
        node.pop("children",None)
    for child,parent in new_parents.items():
        nodes[parent].setdefault("children",[]).append(child)

    child_map = {"Spine":"Chest","Chest":"UpperChest","UpperChest":"Neck","Neck":"Head"}
    for side in ("Left","Right"):
        for chain in [("Shoulder","UpperArm","LowerArm","Hand","MiddleProximal"),
                      ("UpperLeg","LowerLeg","Foot","Toes"),
                      ("ThumbMetacarpal","ThumbProximal","ThumbDistal"),
                      *[(f+"Proximal",f+"Intermediate",f+"Distal") for f in ("Index","Middle","Ring","Little")]]:
            child_map.update({side+a:side+b for a,b in zip(chain,chain[1:])})
    new = {i:matrix.copy() for i,matrix in old.items()}
    for name,i in canonical.items():
        if name in profile:
            matrix = np.eye(4)
            matrix[:3,3] = positions[name]
            matrix[:3,:3] = canonical_basis(profile,name,positions,child_map)
            new[i] = matrix
    convert = {}
    for name,i in canonical.items():
        c_local = np.linalg.inv(new[new_parents[i]])@new[i] if i in new_parents else new[i]
        write_trs(nodes[i],c_local)
        if i in old_ids:
            old_local = np.linalg.inv(old[parents[i]])@old[i] if i in parents else old[i]
            offset = np.linalg.inv(old[i])@new[i]
            convert[i] = (c_local@np.linalg.inv(offset)@np.linalg.inv(old_local),offset)
    locked = [(p["attributes"]["POSITION"],p["indices"],p.get("targets",[]))
              for m in doc.get("meshes",[]) for p in m["primitives"]]
    slots = {name:i for i,name in enumerate(EXTRAS,start=80)}
    spans = {}
    if locked:
        spans = recorded["eyes"]
    counts = redistribute(doc,binary,old_slots,slots,spans) if locked else {}
    if locked:
        surface = doc["meshes"][2]["primitives"][0]
        attributes = surface["attributes"]
        arrays = {key:accessor(doc,binary,index).copy() for key,index in attributes.items()}
        faces = accessor(doc,binary,surface["indices"]).copy().reshape(-1,3)
        result, faces, counts["Jaw"] = mouth.sculpt(source.name,arrays,faces,old_slots["Head"],slots["Jaw"])
        for key, index in {**attributes, "indices":surface["indices"]}.items():
            values = faces.ravel() if key=="indices" else result[key]
            entry = doc["accessors"][index]
            view = doc["bufferViews"][entry["bufferView"]]
            view.update(byteOffset=len(binary),byteLength=values.nbytes)
            entry["count"] = len(values)
            if "min" in entry:
                entry.update(min=values.min(0).tolist(),max=values.max(0).tolist())
            binary.extend(values.tobytes())
            binary.extend(bytes(-len(binary)%4))
    if counts and any(not count for count in counts.values()):
        raise ValueError(f"Unweighted intended joint: {counts}")
    # Append rather than reorder: the sleeve fitter addresses the original
    # 80 bind slots by number. The Blink morph is untouched.
    new_ids = old_ids+[canonical[name] for name in slots]
    skin["joints"], skin["skeleton"] = new_ids,root
    skin["inverseBindMatrices"] = append(doc,binary,[np.linalg.inv(new[i]).T for i in new_ids],"MAT4")
    for clip in doc.get("animations",[]):
        channels, samplers = [],[]
        for channel in clip["channels"]:
            target = channel["target"]
            i,kind = target["node"],target["path"]
            if kind=="scale":
                continue
            if i not in convert or kind not in ("rotation","translation"):
                raise ValueError("Expected a baked body animation.")
            sampler = clip["samplers"][channel["sampler"]].copy()
            if sampler.get("interpolation","LINEAR") not in ("LINEAR","STEP"):
                raise ValueError("Prototype accepts #35 linearly baked tracks only.")
            keys = accessor(doc,binary,sampler["output"]).copy()
            left,right = convert[i]
            if kind=="rotation":
                q = Rotation.from_matrix(left[:3,:3])*Rotation.from_quat(keys)*Rotation.from_matrix(right[:3,:3])
                result = q.as_quat()
                for k in range(1,len(result)):
                    if result[k]@result[k-1]<0:
                        result[k] *= -1
                sampler["output"] = append(doc,binary,result,"VEC4")
            else:
                sampler["output"] = append(doc,binary,keys@left[:3,:3].T+left[:3,3],"VEC3")
            channels.append({**channel,"sampler":len(samplers)})
            samplers.append(sampler)
        clip["channels"],clip["samplers"] = channels,samplers
    if locked:
        # Drop the superseded Skin payload after replacing its buffer views.
        packed = bytearray()
        for view in doc["bufferViews"]:
            start = view.get("byteOffset",0)
            view["byteOffset"] = len(packed)
            packed.extend(binary[start:start+view["byteLength"]])
            packed.extend(bytes(-len(packed)%4))
        binary = packed
    doc["buffers"][0]["byteLength"] = len(binary)
    write_glb(destination,doc,binary)
    print(destination.name,len(new_ids),"bones",counts)


def validate_body_source(source, doc, binary, recorded):
    if recorded and hashlib.sha256(source.read_bytes()).hexdigest() == recorded["sha256"]:
        return
    reference = ROOT / "avatar" / source.name
    if not recorded or hashlib.sha256(reference.read_bytes()).hexdigest() != recorded["sha256"]:
        raise ValueError("Eye partition requires its pinned Traveler body reference.")
    reference_doc, reference_binary = read_glb(reference)
    if doc != reference_doc or len(binary) != len(reference_binary):
        raise ValueError("Alternate body must retain the pinned Traveler GLB layout.")
    surface = doc["meshes"][2]["primitives"][0]
    color = doc["accessors"][surface["attributes"]["COLOR_0"]]
    view = doc["bufferViews"][color["bufferView"]]
    if color["componentType"] != 5123 or color["type"] != "VEC4" or view.get("byteStride", 8) != 8:
        raise ValueError("Expected tightly packed 16-bit RGBA in the Traveler skin.")
    start = view["byteOffset"] + color.get("byteOffset", 0)
    end = start + color["count"] * 4 * 2
    if binary[:start] != reference_binary[:start] or binary[end:] != reference_binary[end:]:
        raise ValueError("Only skin vertex paint may change in an alternate body.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--clip",type=Path,action="append",default=[])
    parser.add_argument("--body-source", type=Path, default=ROOT / "avatar",
                        help="Folder with both bodies. Alternate exports may only change skin vertex paint.")
    args = parser.parse_args()
    profile = json.loads(args.profile.read_text())
    if set(profile)!=set(BODY)|set(EXTRAS):
        raise ValueError("Use the actual 56-slot Godot SkeletonProfileHumanoid dump.")
    output = args.out.resolve()
    if output.is_relative_to(ROOT) and not output.is_relative_to(ROOT/"build"):
        raise ValueError("Use a new external directory or ignored build/.")
    sources = [args.body_source / name for name in ("TravelFar.glb", "Traveler.glb")]
    sources += [ROOT / "avatar" / "Actions.glb"] + args.clip
    if len({source.name for source in sources})!=len(sources):
        raise ValueError("Duplicate clip file name.")
    output.mkdir(parents=True,exist_ok=False)
    if output.is_relative_to(ROOT/"build"):
        (ROOT/"build/.gdignore").touch()
    for source in sources:
        bake(source,output/source.name,profile)


if __name__=="__main__":
    main()
