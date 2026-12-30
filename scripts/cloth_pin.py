"""Local fold mask, in original vertex order. Run from Blender to save painted deltas."""
import json
from pathlib import Path
import bpy

TARGETS = ('knife pleats', 'folded shoulders')
GROUP = 'LocalPin'
path = Path(__file__).with_name('cloth_pin.json')


def default(obj, v):
    # No extra motion above the waistband or on the fitted wrist rim.
    skirt = TARGETS[0] in obj.name
    t = ((v.co.z-.823)/.17 if skirt else (v.co.z-.865)/.305)
    u = max(0., min(1., t))
    return u*u*(3.-2.*u)


def prepare(parts):
    edits = json.loads(path.read_text()) if path.exists() else {}
    for label in TARGETS:
        obj, = [o for o in parts if label in o.name]
        group = obj.vertex_groups.new(name=GROUP)
        assert group.name == GROUP
        values = edits.pop(obj.name, {})
        for v in obj.data.vertices:
            weight = values.pop(str(v.index), default(obj,v))
            assert 0 <= weight <= 1
            group.add([v.index], weight, 'REPLACE')
        assert not values
    assert not edits
    bpy.context.view_layer.update()


if __name__ == '__main__':
    # Run only on the generated, unmodified-topology painting copy.
    edits = {}
    for label, count in zip(TARGETS, (7199,11530)):
        obj, = [o for o in bpy.context.scene.objects if label in o.name and GROUP in o.vertex_groups]
        assert len(obj.data.vertices)==count and obj.mode=='OBJECT'
        idx = obj.vertex_groups[GROUP].index
        values = {}
        for v in obj.data.vertices:
            weight = next((g.weight for g in v.groups if g.group==idx),0.)
            if abs(weight-default(obj,v))>1e-5:
                values[str(v.index)] = round(weight,6)
        if values:
            edits[obj.name] = values
    path.write_text(json.dumps(edits,indent=2)+'\n')
