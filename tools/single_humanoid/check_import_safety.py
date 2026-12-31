"""Blender-only regression for relative local URI handling and a saved action."""
import json
from pathlib import Path
import struct
import sys
import tempfile

import bpy

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"motion"))
from retarget import dependencies


def container(path, uri):
    body = json.dumps({"asset":{"version":"2.0"},"buffers":[{"byteLength":4,"uri":uri}]}).encode()
    body += b" "*(-len(body)%4)
    path.write_bytes(struct.pack("<4sIII4s",b"glTF",2,20+len(body),len(body),b"JSON")+body)


with tempfile.TemporaryDirectory() as d:
    path = Path(d)/"A.glb"
    (path.parent/"sidecar.bin").write_bytes(b"test")
    container(path,"sidecar.bin")
    assert len(dependencies(path))==1
    print("PASS GLB local sidecar fingerprinted")
    for uri in ["https://example.test/mesh.bin","../outside.bin","%2e%2e/outside.bin",
                "file:///tmp/file.bin","/tmp/file.bin"]:
        container(path,uri)
        try:
            dependencies(path)
        except ValueError as exc:
            assert "relative local files" in str(exc)
        else:
            raise AssertionError("Unsafe GLB URI accepted: "+uri)
    print("PASS GLB external and escaping sidecars rejected")
if "--" in sys.argv:
    path = sys.argv[sys.argv.index("--")+1]
    bpy.ops.wm.open_mainfile(filepath=path,load_ui=False,use_scripts=False)
    assert sorted(mesh.name for mesh in bpy.data.meshes)==["Blink","Locks","Silk","Skin"]
    assert not list(bpy.data.images), [im.name for im in bpy.data.images]
    assert all(mesh.users>0 for mesh in bpy.data.meshes)
    print("PASS saved .blend retains only four target meshes and no source images")
