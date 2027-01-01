"""Make a separate, editable material reference from Traveler's spread pose."""

from pathlib import Path
import sys
import bpy
import numpy as np

assert bpy.app.version == (4, 3, 2)
out = Path(sys.argv[-1]).resolve()
out.mkdir(parents=True, exist_ok=True)
scene = bpy.context.scene
scene.frame_set(1081)
source = bpy.data.objects["Kosode  /  folded shoulders"]
lining = source.modifiers[-1]
assert lining.type == "SOLIDIFY"
lining.show_viewport = False
bpy.context.view_layer.update()
deps = bpy.context.evaluated_depsgraph_get()
evaluated = source.evaluated_get(deps).data
mesh = bpy.data.meshes.new("Kosode • cut reference")
mesh.from_pydata([v.co[:] for v in evaluated.vertices], [], [p.vertices[:] for p in evaluated.polygons])
mesh.update()
# The garment is the sole linked object. Keep the source sewing marks and
# original vertex order, but do not make a second animated character.
assert len(mesh.vertices) == len(source.data.vertices)
for side in "LR":
    for name in ("Sodetsuke", "Sodeguchi", "Furi", "Sodeshita", "Sodeyama"):
        mark = evaluated.attributes[name + "." + side]
        assert mark.domain == "POINT"
        copy = mesh.attributes.new(mark.name, mark.data_type, mark.domain)
        for src, dst in zip(mark.data, copy.data, strict=True):
            dst.value = src.value
collection = bpy.data.collections.new("Sleeve cut • material study")
garment = bpy.data.objects.new("Spread • sleeve ease", mesh)
collection.objects.link(garment)
scene.collection.children.link(collection)
solid = garment.modifiers.new("Turned lining", "SOLIDIFY")
solid.thickness = lining.thickness
solid.offset = lining.offset
mesh.name = "Kosode • cut reference"
garment.shape_key_add(name="Original spread")
base = np.array([tuple(v.co) for v in mesh.vertices])
x, _, h = base.T
u = abs(x)


def ramp(a, b, t):
    s = np.clip((t - a) / (b - a), 0.0, 1.0)
    return s * s * (3 - 2 * s)


# Distribute the extra width in two zones. Keep the sewn line and neck still.
# The closed bottom gets less than the elbow, the inner corner rounds inward.
shoulder = ramp(0.145, 0.338, u)
elbow = ramp(0.275, 0.565, u)
upper = ramp(1.055, 1.345, h)
hem = (1 - upper) * ramp(0.145, 0.215, u) * (1 - ramp(0.18, 0.39, u))
for ease in (55, 92):
    key = garment.shape_key_add(name=f"Elbow ease {ease} mm", from_mix=False)
    points = base.copy()
    points[:, 0] += np.sign(x) * (
        0.001 * ease * (0.38 * shoulder + 0.62 * elbow) * (0.40 + 0.60 * upper) - 0.025 * hem
    )
    key.data.foreach_set("co", points.astype("f").ravel())
    key.value = float(ease == 92)
    assert np.array_equal(points[u <= 0.145], base[u <= 0.145])
# This is a material reference, not a new rig or a shot from Traveler.
scene.collection.children.unlink(collection)
bpy.data.libraries.write(str(out / "SleeveCut.blend"), {collection}, fake_user=True, compress=True)
