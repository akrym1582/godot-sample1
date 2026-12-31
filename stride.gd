extends RefCounted

const ENTER := .90
const EXIT := .72
const HOLD := .36
const WALK := 2.15

var sprint_speed := 11.
var high_time := 0.
var sprinting := false
var air_used := false

func stop() -> void:
	high_time = 0.
	sprinting = false

func steer(current: Vector2, direction: Vector2, grounded: bool, delta: float, walk_speed := WALK) -> Vector2:
	var tilt := direction.length()
	if tilt < EXIT:
		stop()
	elif not sprinting:
		high_time = high_time + delta if tilt >= ENTER else 0.
		sprinting = high_time >= HOLD
	var target := direction * (sprint_speed if sprinting else walk_speed)
	var rate := 42. if target.length_squared() < current.length_squared() else 25.
	# Brake lateral momentum promptly when turning into a narrow doorway.
	if grounded and tilt > 0. and current.normalized().dot(direction.normalized()) < .96:
		rate = 125.
	return current.move_toward(target,rate * delta * (1. if grounded else .72))

func jump(pressed: bool, grounded: bool) -> bool:
	if grounded:
		air_used = false
	elif air_used:
		return false
	elif pressed:
		air_used = true
	return pressed
