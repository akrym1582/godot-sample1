"""Blender 4.3.2. Neutral collision envelope, in metres. Never remesh the hero."""
import bpy, bmesh
from mathutils import Matrix, Vector
import numpy as np
from scipy.spatial import cKDTree

def xyz(o):
    return np.array([tuple(o.matrix_world@v.co) for v in o.data.vertices])

def activate(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active=o

def largest(b):
    todo=set(b.verts)
    groups=[]
    while todo:
        q=[todo.pop()]
        for v in q:
            for e in v.link_edges:
                w=e.other_vert(v)
                if w in todo:
                    q.append(w)
                    todo.remove(w)
        groups.append(q)
    groups.sort(key=len,reverse=True)
    for g in groups[1:]:
        bmesh.ops.delete(b,geom=g,context='VERTS')
    return len(groups)

def make(col,rig):
    b=bmesh.new()
    src=[]
    W=[]
    names=[bone.name for bone in rig.data.bones]
    for o in bpy.context.scene.objects:
        if not o.name.startswith(('Arms ','Face  ','Waist ','Legs ','Auricles')):continue
        p=xyz(o)
        src.extend(p)
        w=np.zeros((len(p),len(names)))
        for v in o.data.vertices:
            for g in v.groups:
                n=o.vertex_groups[g.group].name
                if n in names:w[v.index,names.index(n)]=g.weight
        W.extend(w)
        vs=[b.verts.new(v) for v in p]
        for f in o.data.polygons:b.faces.new([vs[i] for i in f.vertices])
    bmesh.ops.holes_fill(b,edges=[e for e in b.edges if e.is_boundary],sides=0)
    bmesh.ops.recalc_face_normals(b,faces=list(b.faces))
    def pad(c,r):
        mat=Matrix.Translation(Vector(c)/1000)@Matrix.Diagonal([x/1000 for x in r]+[1])
        bmesh.ops.create_uvsphere(b,u_segments=28,v_segments=18,radius=1,matrix=mat)
    pad((0,0,1137),(99,64,96))
    pad((0,0,994),(129,86,85))
    for side in [-1,1]:
        pad((side*99,0,1410),(74,47,46))
        pad((side*94,0,111),(31,36,77))
        pad((side*94,-11,75),(34,53,49))
        pad((side*94,-58,52),(39,106,29))
        pad((side*94,-124,47),(41,44,22))
        pad((side*94,23,51),(32,42,33))
    me=bpy.data.meshes.new('Continuous fit shell')
    b.to_mesh(me);b.free()
    o=bpy.data.objects.new('00 | Fit form • technical only',me)
    col.objects.link(o);activate(o)
    me.remesh_voxel_size=.005
    me.use_remesh_preserve_volume=False
    bpy.ops.object.voxel_remesh()
    b=bmesh.new()
    b.from_mesh(me)
    largest(b)
    for _ in range(4):bmesh.ops.smooth_vert(b,verts=list(b.verts),factor=.54,use_axis_x=True,use_axis_y=True,use_axis_z=True)
    b.to_mesh(me);b.free()
    dec=o.modifiers.new('Envelope resolution','DECIMATE')
    dec.ratio=min(1,24500/len(me.vertices))
    bpy.ops.object.modifier_apply(modifier=dec.name)
    b=bmesh.new();b.from_mesh(me)
    bad=sum(not e.is_manifold for e in b.edges)
    meta=dict(vertices=len(b.verts),faces=len(b.faces),components=largest(b),
              nonmanifold_edges=bad,volume_l=round(1000*b.calc_volume(),3),
              euler=len(b.verts)-len(b.edges)+len(b.faces))
    print('SHELL',meta,flush=True)
    assert not bad and meta['components']==1 and all(v.is_manifold for v in b.verts)
    b.free()
    p=xyz(o)
    dist,ix=cKDTree(src).query(p,k=10)
    w=(np.array(W)[ix]/(.003+dist[:,:,None])**2).sum(axis=1)
    w/=np.maximum(1.e-8,w.sum(axis=1,keepdims=True))
    for s,tag in [(1,'L'),(-1,'R')]:
        foot=np.clip((.149-p[:,2])/.058,0,1)*(s*p[:,0]>0)
        w*=1-foot[:,None]
        w[:,names.index('Foot'+tag)]+=foot
    # diffuse weights over the new bridges, not across close opposing surfaces
    a,c=np.array([e.vertices[:] for e in me.edges]).T
    a,c=np.r_[a,c],np.r_[c,a]
    from scipy.sparse import csr_matrix
    A=csr_matrix((1/np.bincount(a)[a],(a,c)),shape=(len(p),len(p)))
    for _ in range(7):w=.55*w+.45*(A@w)
    w[w<.002]=0
    assert w.sum(axis=1).min()>.001
    w/=w.sum(axis=1,keepdims=True)
    for j,n in enumerate(names):
        indices=np.where(w[:,j]>0)[0]
        if not len(indices):continue
        g=o.vertex_groups.new(name=n)
        for i in indices:g.add([int(i)],float(w[i,j]),'REPLACE')
    mod=o.modifiers.new('Source joints • preserve volume','ARMATURE')
    mod.object=rig;mod.use_deform_preserve_volume=True
    o.hide_render=True
    o.display_type='WIRE'
    o['role']='Fit envelope, not render skin. Inferred waist, shoulder bridges and boot lasts.'
    return o,meta
