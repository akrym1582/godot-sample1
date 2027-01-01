import bpy,sys,json
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
from form import make,xyz
out=Path(sys.argv[sys.argv.index('--')+1]).resolve()
out.mkdir(parents=True,exist_ok=True)
scene=bpy.context.scene
def collection(name):
    c=bpy.data.collections.new(name);scene.collection.children.link(c);return c
rig=bpy.data.objects['Traveler']
shell,report=make(collection('20 | Measurement'),rig)
data={}
for f in [1081,1,169,1177]:
    scene.frame_set(f)
    dep=bpy.context.evaluated_depsgraph_get()
    ob=shell.evaluated_get(dep)
    v=xyz(ob)
    p=np.array([tuple(rig.matrix_world@b.head) for b in rig.pose.bones])
    print('POSE',f,v.min(0),v.max(0),flush=True)
    data['v'+str(f)]=v
    data['bones'+str(f)]=p
data['names']=np.array([b.name for b in rig.pose.bones])
data['tri']=np.array([t.vertices[:] for t in shell.data.loop_triangles])
np.savez_compressed(out/'form.npz',**data)
(out/'form.json').write_text(json.dumps(report,indent=2))
scene.frame_set(1081)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'base.blend'),compress=True)
