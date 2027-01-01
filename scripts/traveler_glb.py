"""Blender 4.3.2, -b --factory-startup -Y --python-exit-code 1 -P scripts/traveler_glb.py"""
import hashlib
import json
from pathlib import Path
import struct
import runpy
import sys
import bpy
import numpy as np

root = Path(__file__).resolve().parents[1]
src = root / 'art/Traveler.blend'
assert bpy.app.version == (4, 3, 2)
assert hashlib.sha256(src.read_bytes()).hexdigest() == '94012349f9024c65c4bba6eabef125ef7655cdea2e352f288189677461c94728'
bpy.ops.wm.open_mainfile(filepath=str(src), load_ui=False, use_scripts=False)
scene = bpy.context.scene
scene.frame_set(1)
rig = scene.objects['Traveler']
bones = list(rig.pose.bones)
names = [b.name for b in bones]
parts = [o for o in scene.objects if o.get('part') and o.visible_get() and not o.hide_render]
assert len(bones) == 51 and len(parts) == 73
# A trial export can keep both the edited Blender source and its derived
# assets outside the production project.
export_dir = root / "avatar"
if "--body-output" in sys.argv:
    export_dir = Path(sys.argv[sys.argv.index("--body-output") + 1]).resolve()
    export_dir.mkdir(parents=True, exist_ok=True)
if "--natural-lips-copy" in sys.argv:
    dest = Path(sys.argv[sys.argv.index("--natural-lips-copy") + 1]).resolve()
    if dest.exists() or dest.suffix != ".blend" or export_dir == root / "avatar":
        raise ValueError("Supply a new Blender copy and a separate body export folder.")
    rouge = scene.objects["Lips  /  rouge"].data.color_attributes["Paint"]
    for tint in rouge.data:
        red, green, blue, alpha = tint.color
        # Retain the variation between lip and rim. Only the painted
        # vermilion surface changes, without a new shader or gloss layer.
        tint.color = (max(0., red - .105), min(1., green + .077),
                      min(1., blue + .059), alpha)
    bpy.context.view_layer.update()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)

eye = ('Eyes ', 'Kohl ', 'Lids ')
# Bake the author standing pose. Keep hierarchy and pivots, align neutral
# local axes to the game axes so pitch and roll work identically on both sides.
def axes(a):
    return a[..., [0, 2, 1]] * np.array([1, 1, -1], np.float32)


def read(data, key, width):
    a = np.empty((len(data), width), np.float32)
    data.foreach_get(key, a.ravel())
    return a


def evaluated(o):
    return o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data


def closed_eyes():
    head = rig.pose.bones['Head'].matrix.copy()
    scene.frame_set(1557)
    transform = np.array(head @ rig.pose.bones['Head'].matrix.inverted(), np.float32)
    closed = {}
    for obj in parts:
        if obj.name.startswith(eye):
            xyz = read(evaluated(obj).vertices, 'co', 3)
            closed[obj.name] = xyz @ transform[:3, :3].T + transform[:3, 3]
    scene.frame_set(1)
    return closed


pin = runpy.run_path(str(root/'scripts/cloth_pin.py'))
pin['prepare'](parts)
if '--paint-copy' in sys.argv:
    dest = Path(sys.argv[sys.argv.index('--paint-copy')+1]).resolve()
    assert dest.suffix == '.blend' and not dest.exists()
    bpy.ops.wm.save_as_mainfile(filepath=str(dest), compress=True)

closed = closed_eyes()
pivots = axes(np.array([b.head[:] for b in bones], np.float32))
nodes = []
for i, b in enumerate(bones):
    origin = pivots[i] - (pivots[names.index(b.parent.name)] if b.parent else 0)
    node = dict(name=b.name, translation=origin.tolist())
    if b.children:
        node['children'] = [names.index(c.name) for c in b.children]
    nodes.append(node)
# Append helper joints only in the game export. Keep all authored joint
# names, pivots and parents, including unused attachment points.
tips = {'Ponytail': ('TailTip', [0, -.194, -.092])}
for side, sign in [('R', -1), ('L', 1)]:
    tips['Drape'+side] = ('Fold'+side, [.020*sign, -.112, -.007])
    tips['Fold'+side] = ('Cuff'+side, [.018*sign, -.133, -.007])
    tips['Thigh'+side] = ('Hem'+side, [0, -.171, 0])
# Coincident children displace the back selvage with no change at bind.
for side in ('L', 'R'):
    tips['Cuff'+side] = ('Leaf'+side, [0, 0, 0])
for parent, (name, offset) in list(tips.items()) + [
        ('Fold'+s, ('Rib'+s, [0, 0, 0])) for s in ('L', 'R')]:
    base = names.index(parent)
    nodes[base].setdefault('children', []).append(len(nodes))
    names.append(name)
    pivots = np.vstack([pivots, pivots[base]+np.array(offset, np.float32)])
    nodes.append(dict(name=name, translation=offset))
# Local controls ride the existing cloth joints at their bind origins.
for side in ('L','R'):
    for parent, prefix in [('Hem', 'Fan'+str(i)) for i in range(5)] + [
            (name, 'Tuck') for name in ('Fold','Cuff','Rib','Leaf')]:
        base = names.index(parent+side)
        nodes[base].setdefault('children', []).append(len(nodes))
        names.append(prefix+parent+side)
        pivots = np.vstack([pivots,pivots[base]])
        nodes.append(dict(name=names[-1],translation=[0,0,0]))
assert len(names)==80
inv = np.repeat(np.eye(4, dtype=np.float32)[None], len(names), axis=0)
inv[:, 3, :3] = -pivots
# One material per batch. Original painted point colors include the iris
# highlights, hems, embroidery, lashes and individual hair streaks.
groups = ['Silk', 'Locks', 'Skin', 'Blink']
rough = [.68, .56, .72, .47]


def batch(name):
    if name.startswith(eye):
        return 3
    if name.startswith(('Coiffure', 'Ponytail')):
        return 1
    if name.startswith(('Legs', 'Face', 'Lip', 'Nostrils', 'Brows', 'Arms', 'Auricles')):
        return 2
    return 0


def pigment(m, name):
    paint = read(m.color_attributes['Paint'].data, 'color', 4)
    if name.startswith(('Face', 'Legs', 'Arms', 'Auricles')):
        # Match the softer studio fill under the island's warm key light.
        paint[:, :3] = paint[:, :3]*[.98, 1.08, 1.16]+[.012, .035, .054]
    if name.startswith('Eyes '):
        # The source Paint layer is sclera only. Use the authored eye
        # coordinates and neutral iris radii, with an analytic carmine iris.
        x, y, _ = read(m.attributes['Eye plane'].data, 'vector', 3).T
        r = np.hypot(x*.951, y*.929)
        iris = np.zeros_like(paint[:, :3]) + [.024, .004, .012]
        red = np.clip((r-.32)*6, 0, 1)*np.clip((.96-r)*7, 0, 1)*np.clip(.52-y, .14, 1)
        iris += red[:, None]*[.71, .037, .021]
        shine = np.clip((.172-np.hypot(x+.30, y-.25))*12, 0, 1)
        iris += shine[:, None]*[1., .92, .82]
        mask = np.clip((1.-r)*16, 0, 1)[:, None]
        paint[:, :3] += mask*(iris-paint[:, :3])
    return paint


def local_controls(obj, m, xyz, joints, weights):
    # Preserve all four original influences. The additional four slots
    # split one weight between coincident parent and child controls.
    extra = np.zeros_like(joints)
    share = np.zeros_like(weights)
    if pin['GROUP'] not in obj.vertex_groups:
        return extra,share
    group = obj.vertex_groups[pin['GROUP']].index
    free = np.array([1.-next((g.weight for g in v.groups if g.group==group),0.)
                     for v in m.vertices], np.float32)
    x,y,h = xyz.T
    if 'knife pleats' in obj.name:
        # Front to back on each half of the flared pattern.
        u = np.arctan2(abs(x+.012)/.21,(-y-.01)/.15)*4/np.pi
        low = np.clip(np.floor(u).astype(int),0,3)
        t = u-low
        for side, k in [('L',0),('R',2)]:
            mask = joints==names.index('Hem'+side)
            w = (weights*mask).sum(axis=1)*free
            weights -= mask*w[:,None]
            controls = np.array([names.index('Fan'+str(i)+'Hem'+side) for i in range(5)])
            extra[:,k] = controls[low]
            extra[:,k+1] = controls[low+1]
            share[:,k] = w*(1-t)
            share[:,k+1] = w*t
    else:
        for side in ('L','R'):
            # A soft inner ridge, fading at both existing boundary rails.
            taper = np.clip(.8-h,0,.26)
            rim = .119 if side=='L' else -.055-.20*taper
            width = .19-.52*taper if side=='L' else .17-.43*taper
            u = np.clip((rim+y)/width,0,1)
            ridge = (4*u*(1-u))**1.3*free
            for name in ('Fold','Cuff','Rib','Leaf'):
                mask = joints==names.index(name+side)
                transfer = mask*weights*ridge[:,None]
                extra[mask] = names.index('Tuck'+name+side)
                share += transfer
                weights -= transfer
    assert np.allclose(weights.sum(axis=1)+share.sum(axis=1),1.,atol=1.e-6)
    return extra,share


def geometry(obj):
    m = evaluated(obj)
    assert obj.matrix_world.is_identity
    xyz = read(m.vertices, 'co', 3)
    color = pigment(m, obj.name)
    normal = read(m.vertices, 'normal', 3)
    ids = {g.index: names.index(g.name) for g in obj.vertex_groups if g.name in names}
    weights = np.zeros((len(xyz), 4), np.float32)
    joints = np.zeros_like(weights, dtype=np.uint8)
    for v in m.vertices:
        row = sorted(((g.weight, ids[g.group]) for g in v.groups if g.group in ids and g.weight > 0), reverse=True)
        assert row
        for j, (w, k) in enumerate(row[:4]):
            joints[v.index, j] = k
            weights[v.index, j] = w
    weights /= weights.sum(axis=1, keepdims=True)
    if 'knife pleats' in obj.name:
        # In the studio, pose-specific drape shapes support the pleats.
        # For continuous gait let each half follow its thigh towards the hem.
        # Match the thigh to pelvis falloff under the cloth. A rigid
        # rear fold otherwise rolls into the hip during a long stride.
        hem = np.clip((1.034-xyz[:, 2])/.258, 0, 1)
        # Retain the fixed waistband while matching the leg below it.
        hem = np.minimum(hem,np.clip((1.006-xyz[:, 2])/.134, 0, 1))
        hem = hem*hem*(3-2*hem)
        left = np.clip(.5+(xyz[:, 0]+.012)*10, 0, 1)
        joints[:, :3] = [names.index(k) for k in ('Pelvis', 'ThighL', 'ThighR')]
        weights[:, :3] = np.stack([1-hem, hem*left, hem*(1-left)], axis=1)
        weights[:, 3] = 0
    # Split only the parent influence. Smooth free-edge falloff in posed
    # metres gives both LODs identical response without simulation meshes.
    if 'knife pleats' in obj.name:
        drivers = [('ThighL', .956, .786), ('ThighR', .956, .786)]
    elif batch(obj.name) == 1:
        drivers = [('Ponytail', 1.57, 1.39)]
    elif 'folded shoulders' in obj.name:
        # Keep the wrist opening fitted. Blend out rigid forearm weights
        # below it. Use the evaluated pattern coordinates for both faces.
        drivers = []
        for side in ('L', 'R'):
            drape = names.index('Drape'+side)
            elbow = names.index('Elbow'+side)
            # Use a fabric coordinate measured from the tilted wrist rim.
            # The forward lip stays fitted. The back opens up sooner.
            width = np.clip((.115+xyz[:, 1])/.17, 0, 1)
            width = width*width*(3-2*width)
            depth = 1.0-xyz[:, 2]+.074*width
            free = np.clip((depth-.055)/.18, 0, 1)
            free = free*free*(3-2*free)
            pair = (weights*((joints == drape) | (joints == elbow))).sum(axis=1)
            # Preserve source influences above the opening. Graduate the
            # two shell faces together over broad, overlapping intervals.
            mask = np.clip((depth+.07)/.15, 0, 1)
            mask = mask*mask*(3-2*mask)
            cloth = (weights*(joints == drape)).sum(axis=1)
            cloth = cloth*(1-mask)+mask*pair*(.13+.54*width+.33*free)
            cloth += (pair-cloth)*free
            weights[(joints == drape) | (joints == elbow)] = 0
            u = np.clip((depth-.035)/.405, 0, 1)
            blend = np.stack([pair-cloth, cloth*(1-u)**3, cloth*3*u*(1-u), cloth*u**3], axis=1)
            chain = [elbow, drape, names.index('Fold'+side), names.index('Cuff'+side)]
            # Taper the width coordinate with the pattern. Keep the
            # wrist lip pinned and shift the back edge onto its own rail.
            # The authored arms are not symmetric in the standing pose.
            taper = np.clip(.8-xyz[:, 2], 0, .26)
            rim = .119 if side == 'L' else -.055-.20*taper
            span = .19-.52*taper if side == 'L' else .17-.43*taper
            back = np.clip((rim + xyz[:, 1]) / span, 0, 1)
            back = back*back*(3-2*back)*free
            # The common four-weight pass below trims small residuals.
            rib = blend[:, 2]*back
            leaf = blend[:, 3]*back
            blend[:, 2] -= rib
            blend[:, 3] -= leaf
            blend = np.column_stack([blend, rib, leaf])
            chain.extend([names.index('Rib'+side), names.index('Leaf'+side)])
            weights = np.column_stack([weights, blend])
            joints = np.column_stack([joints, np.broadcast_to(np.array(chain, np.uint8), blend.shape)])
    else:
        drivers = []
    for parent, start, end in drivers:
        split = np.clip((start-xyz[:, 2])/(start-end), 0, 1)
        split = split*split*(3-2*split)
        transfer = np.where(joints == names.index(parent), weights*split[:, None], 0)
        weights -= transfer
        weights = np.column_stack([weights, transfer.sum(axis=1)])
        joints = np.column_stack([joints, np.full(len(xyz), names.index(tips[parent][0]), np.uint8)])
    if drivers or 'folded shoulders' in obj.name:
        order = np.argsort(-weights, axis=1, kind='stable')[:, :4]
        weights = np.take_along_axis(weights, order, axis=1)
        joints = np.take_along_axis(joints, order, axis=1)
        weights /= weights.sum(axis=1, keepdims=True)
        joints[weights == 0] = 0
    tri = np.empty(len(m.loop_triangles)*3, np.uint32)
    m.loop_triangles.foreach_get('vertices', tri)
    # 16-bit linear paint preserves soft dark hair gradients.
    attrs = dict(POSITION=axes(xyz), NORMAL=axes(normal), COLOR_0=np.rint(color.clip(0, 1)*65535).astype(np.uint16),
                 JOINTS_0=joints, WEIGHTS_0=weights)
    if batch(obj.name)==0:
        attrs['JOINTS_1'],attrs['WEIGHTS_1'] = local_controls(obj,m,xyz,joints,weights)
    if obj.name in closed:
        attrs['blink'] = axes(read(m.attributes['LidTravel'].data, 'vector', 3))
    return attrs, tri


def export(filename, objects):
    spans = {}
    payload = bytearray()
    accessors, views, meshes, instances = [], [], [], []

    def put(a, normalized=False):
        assert np.isfinite(a).all()
        size = a.shape[1] if a.ndim > 1 else 1
        kind = {1:'SCALAR', 3:'VEC3', 4:'VEC4', 16:'MAT4'}[size]
        component = {'uint8':5121, 'uint16':5123, 'uint32':5125, 'float32':5126}[a.dtype.name]
        views.append(dict(buffer=0, byteOffset=len(payload), byteLength=a.nbytes))
        payload.extend(a.tobytes())
        payload.extend(bytes(-len(payload) % 4))
        item = dict(bufferView=len(views)-1, componentType=component, count=len(a), type=kind)
        if kind == 'VEC3':
            item.update(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())
        if normalized:
            item['normalized'] = True
        accessors.append(item)
        return len(accessors)-1

    for i, label in enumerate(groups):
        arrays, indices, offset = {}, [], 0
        for obj in objects:
            if batch(obj.name) != i:
                continue
            attrs, tri = geometry(obj)
            spans[obj.name] = (i,offset,len(attrs['POSITION']))
            indices.append(tri+offset)
            offset += len(attrs['POSITION'])
            for key, a in attrs.items():
                arrays.setdefault(key, []).append(a)
        attrs = {k:put(np.concatenate(v), k=='COLOR_0') for k,v in arrays.items()}
        tri = np.concatenate(indices)
        print(filename, label, offset, len(tri)//3)
        prim = dict(attributes=attrs, indices=put(tri.astype(np.uint16) if offset < 65535 else tri), material=i)
        mesh = dict(name=label, primitives=[prim])
        if 'blink' in attrs:
            prim['targets'] = [dict(POSITION=attrs.pop('blink'))]
            mesh.update(extras=dict(targetNames=['Blink']), weights=[0.])
        meshes.append(mesh)
        instances.append(dict(name=label, mesh=i, skin=0))
    if '--contact-map' in sys.argv:
        folder = root/'build'
        folder.mkdir(exist_ok=True)
        (folder/(filename+'.json')).write_text(json.dumps(spans))
    skin = dict(joints=list(range(len(names))), skeleton=0, inverseBindMatrices=put(inv.reshape(-1,16)))
    materials = [dict(name=n, doubleSided=True, pbrMetallicRoughness=dict(metallicFactor=0., roughnessFactor=rough[i])) for i,n in enumerate(groups)]
    doc = dict(asset=dict(version='2.0'), scene=0, scenes=[dict(nodes=[0]+list(range(len(names), len(names)+len(groups))))], nodes=nodes+instances,
               meshes=meshes, materials=materials, skins=[skin], accessors=accessors, bufferViews=views, buffers=[dict(byteLength=len(payload))])
    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' '*(-len(js)%4)
    data = struct.pack('<4sIII4s', b'glTF', 2, 28+len(js)+len(payload), len(js), b'JSON') + js
    (export_dir/filename).write_bytes(data + struct.pack('<I4s', len(payload), b'BIN\0') + payload)


for obj in parts:
    if obj.name in closed:
        delta = closed[obj.name]-read(evaluated(obj).vertices, 'co', 3)
        assert len(obj.data.vertices)==len(delta)
        obj.data.attributes.new('LidTravel', 'FLOAT_VECTOR', 'POINT').data.foreach_set('vector', delta.ravel())
bpy.context.view_layer.update()
export('Traveler.glb', parts)
# Keep both faces of the kosode. Simplifying the 0.94 mm lining and shell
# independently makes them cross. Simplify the shared pattern instead, then
# let Solidify build a matching lining, cuffs and rim from the same edges.
far = []
for o in parts:
    if any(k in o.name for k in ('flyaways','reflected silk','free tips','escaping locks','Nails','Lip dew')):
        continue
    far.append(o)
    mod = o.modifiers.new('Phone distance', 'DECIMATE')
    if 'folded shoulders' in o.name:
        assert o.modifiers[-2].type == 'SOLIDIFY'
        with bpy.context.temp_override(object=o, active_object=o):
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        assert o.modifiers[-1].type == 'SOLIDIFY'
        mod.ratio = .16
    elif "knife pleats" in o.name:
        mod.ratio = .14
    elif o.name in closed:
        mod.ratio = .093
    elif o.name.startswith(('Face','Lips','Brows','Auricles','Sakura')):
        mod.ratio = .12
    elif o.name.startswith(('Coiffure','Ponytail')):
        mod.ratio = .34 if 'cascading locks' in o.name else .21
    else:
        mod.ratio = .057
bpy.context.view_layer.update()
export('TravelFar.glb', far)
