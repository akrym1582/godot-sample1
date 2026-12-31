extends Control

const LAB := preload("res://motion_lab/lab.gd")
var lab: LAB

func _ready() -> void:
	if OS.has_feature("rig_preview"):
		enter_game.call_deferred()
		return
	lab = LAB.new()
	add_child(lab)
	lab.game_requested.connect(enter_game)

func enter_game() -> void:
	if lab and lab.stage.actor.registration.capabilities.game_test:
		var game := preload("res://main.tscn").instantiate()
		game.model.registration = lab.stage.actor.registration
		get_tree().change_scene_to_node(game)
		return
	get_tree().change_scene_to_file("res://main.tscn")
