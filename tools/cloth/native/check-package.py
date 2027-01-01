"""Audit an Android validation export. Run ONLY on a trusted local build."""
import hashlib
import pathlib
import re
import struct
import subprocess
import sys
import zipfile

apk, abi, source = sys.argv[1:4]
trial = sys.argv[4:] in (["trial"], ["trial-replay"])
ui = sys.argv[4:] == ["ui"]
machine = {"arm64-v8a": 183, "x86_64": 62}[abi]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def audit(elf, path):
    require(elf[:6] == b"\x7fELF\x02\x01" and struct.unpack_from("<H", elf, 18)[0] == machine, path)
    start = struct.unpack_from("<Q", elf, 32)[0]
    size, count = struct.unpack_from("<HH", elf, 54)
    loads = []
    for i in range(count):
        kind, flags, offset, address, _, _, _, align = struct.unpack_from("<II6Q", elf, start + i * size)
        if kind == 1:
            require(align >= 16384 and (address - offset) % 16384 == 0 and flags & 3 != 3, path)
            loads.append(align)
    require(loads, path)
    print(path, loads, hashlib.sha256(elf).hexdigest())


with zipfile.ZipFile(apk) as z, open(apk, "rb") as f:
    libs = [p for p in z.namelist() if p.startswith("lib/") and p.endswith(".so")]
    require({p.split("/")[1] for p in libs} == {abi}, libs)
    plugin = f"lib/{abi}/libpanel.so"
    require(libs.count(plugin) == 1 and len(libs) == len(set(libs)), libs)
    notice = pathlib.Path("tools/cloth/native/THIRD_PARTY.txt").read_bytes()
    require(z.read("assets/panel/THIRD_PARTY.txt")==notice, "notices mismatch")
    require(notice in z.read("assets/GodotNotices.txt"), "missing in-app notice")
    require(b"sleeve_init" in z.read("assets/panel/sleeve.gdextension"), "descriptor missing")
    require(b"panel/sleeve.gdextension" in z.read("assets/.godot/extension_list.cfg"), "not registered")
    if trial:
        import json
        catalog = json.loads(z.read("assets/motion_lab/catalog.json"))
        require(len(catalog["clips"]) == 72, "motion catalog")
        require(z.read("assets/GodotNotices.txt") == pathlib.Path("GodotNotices.txt").read_bytes(),
                "notice content mismatch")
        require(bool(z.read("assets/notices.gdc")), "missing notice UI")
        require(not any(re.search(r"wardrobe|catalog[.]tres|[.](bvh|fbx)$", name, re.I)
                        for name in z.namelist()), "unexpected donor or comparison assets")
        config = json.loads(z.read("assets/motion_lab/models.json"))
        require(config["default"] == "traveler-pocket-d" and len(config["models"]) == 1 and
                config["models"][0]["native_bag"], "single D model")
        require(z.read("assets/panel/bag.json") == pathlib.Path("panel/bag.json").read_bytes(), "bag topology payload")
        record = json.loads(z.read("assets/panel/master.json"))
        require(record == json.loads(pathlib.Path("panel/master.json").read_bytes()), "master provenance")
        require(hashlib.sha256(z.read("assets/panel/bag.json")).hexdigest()
                == record["outputs"]["tailored-d.json"], "wrong fitted sleeves")
        require({name: config["models"][0][key] for name, key in
                 (("Traveler.scn", "near"), ("TravelFar.scn", "far"))}
                == {name: "res://panel/bodies/" + name for name in record["packed"]}, "body stage paths")
        for name, expected in record["packed"].items():
            require(hashlib.sha256(z.read("assets/panel/bodies/"+name)).hexdigest() == expected, name)
        for name in ("Traveler", "TravelFar"):
            require(f"assets/avatar/{name}.glb.import" in z.namelist(), "legacy bind reference")
            require(f"assets/avatar/humanoid/{name}.scn" not in z.namelist(), "obsolete display copy")
        require(not any(x.startswith("assets/art/") or "traveler-continuous-study" in x
                        or x == "assets/motion_lab/research-models.json" for x in z.namelist()),
                "comparison assets present")
        command_line = z.read("assets/_cl_") if "assets/_cl_" in z.namelist() else b""
        require(b"--native-panel" not in command_line and b"--bag-trial" not in command_line, "solver needs flags")
        if sys.argv[-1] == "trial":
            require(b"PanelReplay" not in z.read("assets/project.binary") and b"--fixed-fps" not in command_line, "UI uses replay")
        else:
            require(b"PanelReplay" in z.read("assets/project.binary"), "missing replay")
    for name in () if trial else ("intrinsic", "spread-cut", "local-folds"):
        resource = f"art/cloth/{name}.json"
        require(z.read(f"assets/{resource}") == pathlib.Path(resource).read_bytes(), resource)
    require(not any(entry.endswith(".blend") for entry in z.namelist()), "unexpected Blender source")
    if trial:
        pass
    elif ui:
        require(b"PanelReplay" not in z.read("assets/project.binary") and
                b"--fixed-fps" not in z.read("assets/_cl_"), "test override in UI")
    else:
        require(b"PanelReplay" in z.read("assets/project.binary") and
                b"PanelReplay" in z.read("assets/.godot/global_script_class_cache.cfg"), "replay boot missing")
    if not trial and (ui or pathlib.Path("art/cloth/pocket.json").exists()):
        for name in ("pocket","pocket-oriented"):
            path = f"art/cloth/{name}.json"
            require(z.read("assets/"+path)==pathlib.Path(path).read_bytes(),path)
        for flag in (b"--bag-trial", b"--pocket-sleeves", b"--surface-fit", b"--rim-contact", b"--face-sweep"):
            require(flag in z.read("assets/_cl_"),str(flag))
    require(trial or b"--native-panel" in z.read("assets/_cl_") and
            b"--jolt-folds" in z.read("assets/_cl_"), "missing replay arguments")
    for path in libs:
        item = z.getinfo(path)
        if item.compress_type == zipfile.ZIP_STORED:
            f.seek(item.header_offset + 26)
            require((item.header_offset + 30 + sum(struct.unpack("<HH", f.read(4)))) % 16384 == 0, path)
        else:
            print("compressed, requires extraction", path)
        audit(z.read(path), path)
    require(z.read(plugin) == pathlib.Path(source).read_bytes(), "wrong extension payload")
    deps = subprocess.check_output(["readelf", "-d", source], text=True)
    require(set(re.findall(r"NEEDED.*?\[(.*?)\]", deps)) <=
            {"liblog.so", "libandroid.so", "libdl.so", "libm.so", "libc.so"}, deps)
    symbols = subprocess.check_output(["nm", "-D", "--defined-only", source], text=True)
    require([line.split()[-1] for line in symbols.splitlines()] == ["sleeve_init"], symbols)
