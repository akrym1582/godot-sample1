"""Measure anterior cheek sections independently of camera lighting."""
import json
from pathlib import Path
import sys

import bpy
from mathutils.bvhtree import BVHTree
import numpy as np


def main():
    output=Path(sys.argv[-1])
    result={}
    for label in ("02 | Near game surfaces","03 | Far game surfaces"):
        obj=next(o for o in bpy.data.collections[label].objects if o.get("game_part")=="Skin")
        mesh=obj.data
        mesh.calc_loop_triangles()
        xyz=[v.co[:] for v in mesh.vertices]
        triangles=[tri.vertices[:] for tri in mesh.loop_triangles]
        skin=BVHTree.FromPolygons(xyz,triangles,all_triangles=True)
        readings=[]
        for x in (-.047,-.039,.051,.059):
            vertices=[]
            for z in np.linspace(1.531,1.609,27):
                hit,normal,_,_=skin.ray_cast((x,-.15,z),(0.,1.,0.),.18)
                if hit is not None:
                    vertices.append([z,float(-hit.y),*normal])
            readings.append({"x":x,"profile":vertices})
        result[label.split()[2]]=readings
    output.write_text(json.dumps(result,indent=2)+"\n")


if __name__=="__main__":
    main()
