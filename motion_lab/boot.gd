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
	get_tree().change_scene_to_file("res://main.tscn")
