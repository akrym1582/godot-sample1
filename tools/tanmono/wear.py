"""Insert sewn 2D pattern fits into the authored Blender project for review."""
import json
from pathlib import Path
import sys

import bmesh
import bpy
import numpy as np

def material(name, rgb):
    mat=bpy.data.materials.new(name)
    mat.diffuse_color=(*rgb,1)
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=(*rgb,1)
    shader.inputs['Roughness'].default_value=.78
    return mat

def insert(out, label):
    source=json.loads((out/'pattern.json').read_text())
    uv=np.array(source['mm'])*.001
    bind=np.array(source['bind'])
    shapes=np.load(out/'fits-crown.npz')
    scene=bpy.context.scene
    assets=bpy.data.collections.new('21 | '+label+' • sewn fitting')
    scene.collection.children.link(assets)
    plant=bpy.data.collections.new('22 | '+label+' • flat sewing lines')
    scene.collection.children.link(plant)
    plant.hide_render=True
    plant.hide_viewport=True
    flat=[]
    bolt=source['layout']
    for n,p in zip(source['names'],uv):
        flat.append((p[0]+bolt[n][0]*.001,p[1]+bolt[n][1]*.001,0))
    fabric=bpy.data.meshes.new('Flat sewing lines')
    fabric.from_pydata(flat,[],source['faces'])
    pattern=bpy.data.objects.new('Flat cut pieces • bolt length along Y',fabric)
    plant.objects.link(pattern)
    pattern['pattern_json'] = json.dumps({
        k:source[k] for k in ('layout','marks','seams','bolt','outer_cut') if k in source
    })
    pattern['workshop_width_mm']=source['bolt'][0]
    panel_names = sorted(set(source['names']))
    panel_ids = {name: index for index, name in enumerate(panel_names)}
    white=material('Ivory woven trial',(.74,.72,.65))
    lining=material('Undyed lining',(.49,.43,.35))
    for frame in [1,1081,169,1177]:
        coords=shapes['fit'+str(frame)]*.001
        faces=[bind[q].tolist() for q in source['faces']]
        me=bpy.data.meshes.new(f'Sewn sewing-line surface {frame}')
        me.from_pydata(coords.tolist(),[],faces)
        # Recalculate before solidifying. Map material coordinates per corner
        # on the welded garment, including both sides of a seam.
        bm=bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.faces.ensure_lookup_table()
        layer=bm.loops.layers.uv.new('Material metres')
        corner_id = bm.loops.layers.int.new('PatternVertexId')
        panel_id = bm.faces.layers.int.new('PatternPanelId')
        for face in bm.faces:
            src=source['faces'][face.index]
            lookup={bind[j]:j for j in src}
            face[panel_id] = panel_ids[source['names'][src[0]]]
            for loop in face.loops:
                vertex = lookup[loop.vert.index]
                loop[layer].uv=uv[vertex]
                loop[corner_id]=vertex
        bm.to_mesh(me)
        bm.free()
        obj=bpy.data.objects.new(f'{label} • source pose {frame}',me)
        assets.objects.link(obj)
        obj.parent=None
        obj['source_pose']=frame
        obj['pattern_panel_names']=panel_names
        me.materials.append(white)
        me.materials.append(lining)
        for poly in me.polygons:
            poly.use_smooth=True
        lining_mod=obj.modifiers.new('Underlayer • 0.94 mm design thickness','SOLIDIFY')
        lining_mod.thickness=.00094
        lining_mod.offset=-1
        lining_mod.material_offset=1
        for key in (1,169,1081,1177):
            obj.hide_render=key!=frame
            obj.keyframe_insert(data_path='hide_render',frame=key)
            obj.hide_viewport=key!=frame
            obj.keyframe_insert(data_path='hide_viewport',frame=key)
    return assets


def hide_artist_kosode():
    for obj in bpy.context.scene.objects:
        if obj.name.startswith(('Kosode  /  folded','Kosode  /  tucked','Kosode  /  crossed')):
            obj.hide_render=True
            obj.hide_set(True)


def main():
    out=Path(sys.argv[sys.argv.index('--')+1]).resolve()
    insert(out, 'Crown fitting reference')
    hide_artist_kosode()
    scene=bpy.context.scene
    scene.frame_set(1)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Traveler-Tanmono-Crown.blend'),compress=True)

if __name__=='__main__':
    main()
