extends "res://tools/single_humanoid/single_traveler.gd"

const NEAR_BODY := preload("res://avatar/humanoid/Traveler.scn")
const FAR_BODY := preload("res://avatar/humanoid/TravelFar.scn")
const WALK := preload("res://avatar/humanoid/Female1Walk.res")
const FLIGHT := preload("res://avatar/humanoid/Female1Flight.res")
const TOUCHDOWN := preload("res://avatar/humanoid/Female1Touchdown.res")

func load_body(near: bool) -> Node3D:
	var body := (NEAR_BODY if near else FAR_BODY).instantiate()
	var skeleton := body.get_node_or_null("Skeleton3D") as Skeleton3D
	if skeleton==null or skeleton.get_bone_count()!=91 or skeleton.find_bone("Jaw")<0:
		body.free()
		push_error("Invalid default Traveler skeleton")
		get_tree().quit(1)
		return null
	return body

func make_motion() -> Motion:
	var result := super.make_motion()
	if result.actions and "--authored-walk" not in OS.get_cmdline_user_args():
		result.actions.add_clip(&"Female1Walk",WALK)
	if result.actions and "--authored-air" not in OS.get_cmdline_user_args():
		result.actions.add_clip(&"Female1Flight",FLIGHT)
		result.actions.add_clip(&"Female1Touchdown",TOUCHDOWN)
	return result

func full_cloth() -> bool:
	return true
