extends CharacterBody3D

signal hit_player

const WARM_UP := 1.0

var target: Node3D
var speed := 4.0
var active := true

var _age := 0.0

@onready var hit_area: Area3D = $HitArea


func _physics_process(delta: float) -> void:
	if not active or target == null:
		return
	_age += delta
	# Grow in first, so a new enemy never hurts the player without warning.
	scale = Vector3.ONE * clampf(_age / WARM_UP, 0.1, 1.0)
	if _age < WARM_UP:
		return

	var to_target := target.global_position - global_position
	to_target.y = 0.0
	velocity = to_target.normalized() * speed
	move_and_slide()
	if to_target.length() > 0.1:
		look_at(global_position + to_target, Vector3.UP)
	if hit_area.overlaps_body(target):
		hit_player.emit()
