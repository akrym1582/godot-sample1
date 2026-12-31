"""Import a candidate GLB as a native Godot AnimationLibrary in a new project."""
import argparse
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]

IMPORT = '''[remap]
importer="animation_library"
importer_version=1
type="AnimationLibrary"

[deps]
source_file="res://Motion.glb"

[params]
animation/fps=60
animation/remove_immutable_tracks=false
_subresources={"nodes":{"PATH:Armature/Skeleton3D":{
"retarget/bone_map":Resource("res://TravelerHumanoid.tres"),
"retarget/bone_renamer/rename_bones":false,
"retarget/rest_fixer/retarget_method":0,
"retarget/rest_fixer/apply_node_transforms":false,
"retarget/rest_fixer/normalize_position_tracks":false,
"retarget/remove_tracks/unimportant_positions":false}}}
'''

CHECK = '''extends SceneTree

func _initialize() -> void:
	var library := load("res://Motion.glb") as AnimationLibrary
	var map := load("res://TravelerHumanoid.tres") as BoneMap
	if not library or not map or library.get_animation_list().size()!=1:
		quit(1)
		return
	var name := library.get_animation_list()[0]
	var clip := library.get_animation(name)
	var hips := false
	var sampled := 0
	for i in clip.get_track_count():
		var path := clip.track_get_path(i)
		if path.get_subname_count()!=1 or map.find_profile_bone_name(path.get_subname(0)).is_empty():
			quit(1)
			return
		hips = hips or path.get_subname(0)==&"Hips"
		if clip.track_get_key_count(i)>1: sampled += 1
	print("Native AnimationLibrary ",name," tracks=",clip.get_track_count()," sampled=",sampled," Hips=",hips)
	quit(int(not hips or sampled!=16))
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("clip",type=Path)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--godot",default="godot")
    args = parser.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(ROOT):
        raise ValueError("Use a disposable project outside the repository.")
    out.mkdir(parents=True,exist_ok=False)
    shutil.copyfile(args.clip,out/"Motion.glb")
    (out/"Motion.glb.import").write_text(IMPORT)
    (out/"project.godot").write_text('config_version=5\n[application]\nconfig/name="Humanoid import check"\n')
    (out/"check.gd").write_text(CHECK)
    subprocess.run([args.godot,"--headless","--path",str(ROOT),"--script",
                    "tools/single_humanoid/profile_dump.gd","--",f"--map={out/'TravelerHumanoid.tres'}"],
                   check=True,stdout=subprocess.DEVNULL)
    subprocess.run([args.godot,"--headless","--path",str(out),"--import"],check=True)
    subprocess.run([args.godot,"--headless","--path",str(out),"--script","check.gd"],check=True)


if __name__=="__main__":
    main()
