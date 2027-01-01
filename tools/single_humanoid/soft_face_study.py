"""Optional Traveler comparison sculpt, with the original palette and expression rig."""
import argparse
import json
from pathlib import Path
import sys

from mathutils import Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
from master_io import bpy,get_values,np,selector


def ramp(lo,hi,x):
    t=np.clip((x-lo)/(hi-lo),0.,1.)
    return t*t*(3.-2.*t)


def edit_face(obj, spans):
    mesh=obj.data
    size=len(mesh.vertices)
    points=get_values(mesh.vertices,"co",(size,3))
    before=points.copy()
    old_normals=get_values(mesh.vertices,"normal",(size,3))
    artist=get_values(mesh.attributes["GameNormal"].data,"vector",(size,3))
    _,start,count=spans["Face  /  cheeks and jaw"]
    face=points[start:start+count]
    x,y,z=face.T.copy()
    side=np.sign(x-.008)
    lateral=abs(x-.008)
    front=ramp(.028,.071,-y)
    cheek=front*ramp(.023,.041,lateral)*(1.-ramp(.047,.075,lateral))
    cheek*=ramp(1.549,1.573,z)*(1.-ramp(1.588,1.605,z))
    jaw=front*ramp(.024,.045,lateral)*(1.-ramp(.060,.078,lateral))
    jaw*=ramp(1.496,1.521,z)*(1.-ramp(1.535,1.566,z))
    lower=front*ramp(1.493,1.516,z)*(1.-ramp(1.523,1.545,z))
    lower*=1.-ramp(.008,.035,lateral)

    # Small geometric changes on the existing model's face only. Stay
    # outside the lash, eyelid, mouth and ear seams.
    face[:,0]+=side*(.0013*cheek-.0021*jaw)
    face[:,1]-=.0018*cheek
    face[:,2]+=.00105*lower+.0007*cheek
    for side_name,sign in (("R",-1.),("L",1.)):
        _,offset,count_brow=spans[f"Brows  /  sable {side_name}"]
        brow=points[offset:offset+count_brow]
        x=brow[:,0]*sign
        phase=(x-x.min())/(x.max()-x.min())
        # Bring the ends gently towards the centre height. No eye, iris,
        # eyelid or mouth vertices change, and color is untouched.
        brow[:,2]+=.0006*(1.-ramp(.16,.42,phase))-.00065*ramp(.57,.94,phase)
        brow[:,1]-=.00012

    mesh.vertices.foreach_set("co",points.ravel())
    mesh.update()
    new_normals=get_values(mesh.vertices,"normal",(size,3))
    changed=np.flatnonzero(np.any(points!=before,axis=1))
    for index in changed:
        n0,n1=Vector(old_normals[index]),Vector(new_normals[index])
        if n0.length_squared>.1 and n1.length_squared>.1:
            artist[index]=tuple(n0.rotation_difference(n1)@Vector(artist[index]))
    mesh.attributes["GameNormal"].data.foreach_set("vector",artist.ravel())
    mesh.normals_split_custom_set_from_vertices(artist.tolist())
    print(obj.name,"edited vertices",len(changed),"max mm",float(np.linalg.norm(points-before,axis=1).max()*1000))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spans",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args(selector())
    if args.output.exists():
        raise ValueError("Use a new comparison Blender path.")
    for collection,name in (("02 | Near game surfaces","Traveler"),("03 | Far game surfaces","TravelFar")):
        obj=next(ob for ob in bpy.data.collections[collection].objects if ob.get("game_part")=="Skin")
        spans=json.loads((args.spans/(name+".glb.json")).read_text())
        edit_face(obj,spans)
    bpy.context.scene["study"]="Optional Traveler face study; no external character assets."
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve()),compress=True)


if __name__=="__main__":
    main()
