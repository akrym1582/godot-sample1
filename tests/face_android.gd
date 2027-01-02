extends "res://tests/tailored_bag_ui.gd"
## Exercise the staged face through the normal Motion Lab and island UI.
const NEAR_SKIN_SHA := "40631f2f176936581c121550679d338a17d3e44e3b12208749101b496ff64b44"
# The Far check hashes the whole Skin, including the remeshed hands.
const FAR_SKIN_SHA := "ae35b7edc6fec32bc79995fa9cd7a169071a27b454469b368fbce5472da407d5"

func face_image(stage) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var viewport := stage.space.get_parent() as SubViewport
	return viewport.get_texture().get_image()

func expression(stage, near: bool) -> void:
	var actor=stage.actor
	var jaw: int=actor.rig.find_bone("Jaw")
	check(jaw>=0 and actor.close==near,"active face LOD and Jaw joint")
	var camera: Camera3D=stage.camera
	var aim := Vector3(.011,1.58,.091)
	camera.size=.29
	camera.position=aim+Vector3(.095,.019,.61)
	camera.look_at(aim)
	var eyes: MeshInstance3D=actor.meshes[3]
	var skin: MeshInstance3D=actor.meshes[2]
	var verts: PackedVector3Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(verts.to_byte_array())
	var exact_sha := hash.finish().hex_encode()
	check(exact_sha==(NEAR_SKIN_SHA if near else FAR_SKIN_SHA),"staged candidate skin vertices")
	print("FACE_MESH near=",near," vertex_sha256=",exact_sha," vertices=",verts.size())
	var rotation: Quaternion=actor.rig.get_bone_pose_rotation(jaw)
	var local_axis: Vector3=actor.rig.get_bone_global_rest(jaw).basis.inverse()*Vector3(.99044,-.01003,-.13757)
	eyes.set_blend_shape_value(0,0.)
	var neutral: Image=await face_image(stage)
	eyes.set_blend_shape_value(0,1.)
	var closed: Image=await face_image(stage)
	eyes.set_blend_shape_value(0,0.)
	actor.rig.set_bone_pose_rotation(jaw,rotation*Quaternion(local_axis.normalized(),deg_to_rad(7.)))
	actor.rig.force_update_all_bone_transforms()
	var opened: Image=await face_image(stage)
	check(not neutral.is_empty() and neutral.get_data()!=closed.get_data(),"Blink changes rendered face")
	check(not opened.is_empty() and neutral.get_data()!=opened.get_data(),"Jaw changes rendered face")
	print("FACE_EXPRESSIONS near=",near," image=",neutral.get_size()," native=",actor.panel_status())
	actor.rig.set_bone_pose_rotation(jaw,rotation)
	stage.update_view()

func run() -> void:
	change_scene_to_file("res://motion_lab/boot.tscn")
	await scene_changed
	var lab=current_scene.lab
	await wait_layout()
	await frames(20)
	verify_actor(lab.stage.actor)
	check(lab.catalog.clips.size()==72,"normal clip catalog")
	lab.stage.playing=false
	await expression(lab.stage,true)
	click(lab.lod)
	await wait_layout()
	await frames(5)
	verify_actor(lab.stage.actor)
	await expression(lab.stage,false)
	click(lab.game)
	await scene_changed
	await frames(20)
	check(current_scene.arm_ready,"normal Game test startup")
	verify_actor(current_scene.model)
	print("FACE_ANDROID_", "FAIL " if failed else "PASS ",OS.get_name())
	quit(int(failed))
