"""Read the Traveler sleeve from Blender 4.3.2 without editing the source."""
from pathlib import Path
import sys

import bpy
import numpy as np

directory = Path(sys.argv[-1])
directory.mkdir(parents=True, exist_ok=True)
assert bpy.app.version == (4, 3, 2)
bpy.context.scene.frame_set(1)
kosode = bpy.data.objects["Kosode  /  folded shoulders"]
lining = kosode.modifiers[-1]
assert lining.type == "SOLIDIFY" and abs(lining.thickness - 0.00094) < 0.00001
seam_names = [f"{role}.{side}" for role in ("Sodetsuke", "Sodeguchi", "Furi", "Sodeshita", "Sodeyama")
              for side in "LR"]


def coordinates(mesh):
    points = np.array([tuple(vertex.co) for vertex in mesh.vertices])
    return points[:, (0, 2, 1)] * (1, 1, -1)


np.save(directory / "source.npy", coordinates(kosode.data))
for lod in ("near", "far"):
    if lod == "far":
        simplification = kosode.modifiers.new("Phone distance", "DECIMATE")
        with bpy.context.temp_override(object=kosode, active_object=kosode):
            bpy.ops.object.modifier_move_up(modifier=simplification.name)
        simplification.ratio = 0.16
    lining.show_viewport = False
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    cloth = kosode.evaluated_get(deps).data
    points = coordinates(cloth)
    faces = np.array([tuple(face.vertices) for face in cloth.polygons])
    marks = np.array([[value.value for value in cloth.attributes[name].data] for name in seam_names])
    lining.show_viewport = True
    bpy.context.view_layer.update()
    shell = coordinates(kosode.evaluated_get(deps).data)
    assert len(shell) == 2 * len(points)
    assert np.allclose(np.linalg.norm(shell[:len(points)] - shell[len(points):], axis=1), 0.00094, atol=0.00001)
    np.savez(directory / f"pattern-{lod}.npz", points=points, faces=faces, mask=marks, thick=shell)
