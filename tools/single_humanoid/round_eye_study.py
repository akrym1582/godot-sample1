"""Soften the outer lids and lashes using one warp for open and closed states."""
import argparse
import json
from pathlib import Path
import sys

from mathutils import Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
from master_io import bpy,get_values,np,selector
from soft_face_study import ramp


def warp(points):
    result=points.copy()
    for cx,cz,sign in ((-.0282,1.6111,-1.),(.0494,1.6101,1.)):
        x,y,z=points.T
        lateral=(x-cx)*sign
        tail=ramp(.007,.019,lateral)*(1.-ramp(.022,.029,lateral))
        band=ramp(cz-.017,cz-.009,z)*(1.-ramp(cz+.012,cz+.022,z))
        mask=tail*band*ramp(.047,.068,-y)
        # Lower the lifted corner and round the top of the outer arch
        # slightly. Apply the same field to the globe's perimeter, liner,
        # lids, and surrounding face to preserve their registration.
        result[:,2]-=.00155*mask
        result[:,2]+=.00040*band*ramp(.001,.008,lateral)*(1.-ramp(.009,.017,lateral))*ramp(.055,.071,-y)
        result[:,0]-=sign*.00035*mask
    return result


def edit(obj, permitted, transform=warp):
    mesh=obj.data
    size=len(mesh.vertices)
    points=get_values(mesh.vertices,"co",(size,3))
    normals=get_values(mesh.vertices,"normal",(size,3))
    authored=get_values(mesh.attributes["GameNormal"].data,"vector",(size,3))
    sample=transform(points)
    sample[~permitted]=points[~permitted]
    if mesh.shape_keys:
        for name in ("Basis","Blink"):
            key=mesh.shape_keys.key_blocks[name]
            xyz=get_values(key.data,"co",(size,3))
            result=transform(xyz)
            result[~permitted]=xyz[~permitted]
            key.data.foreach_set("co",result.ravel())
    mesh.vertices.foreach_set("co",sample.ravel())
    mesh.update()
    changed=np.flatnonzero(np.any(sample!=points,axis=1))
    revised=get_values(mesh.vertices,"normal",(size,3))
    for i in changed:
        first,last=Vector(normals[i]),Vector(revised[i])
        if min(first.length_squared,last.length_squared)>.1:
            authored[i]=tuple(first.rotation_difference(last)@Vector(authored[i]))
    mesh.attributes["GameNormal"].data.foreach_set("vector",authored.ravel())
    mesh.normals_split_custom_set_from_vertices(authored.tolist())
    print(obj.name,len(changed),"edited vertices; maximum movement mm",
          float(np.linalg.norm(sample-points,axis=1).max()*1000))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spans",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args(selector())
    if args.output.exists():
        raise ValueError("Use a new study file.")
    for label,name in (("02 | Near game surfaces","Traveler"),("03 | Far game surfaces","TravelFar")):
        spans=json.loads((args.spans/(name+".glb.json")).read_text())
        for obj in bpy.data.collections[label].objects:
            part=obj.get("game_part")
            if part not in ("Skin","Blink"):
                continue
            allowed=np.zeros(len(obj.data.vertices),dtype=bool)
            for key,(group,start,count) in spans.items():
                if (part=="Blink" and group==3) or (part=="Skin" and key.startswith("Face  /  ")):
                    allowed[start:start+count]=True
            edit(obj,allowed)
    bpy.context.scene["study"]="Softer outer eyelids with the natural Traveler palette."
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()),compress=True)


if __name__=="__main__":
    main()
