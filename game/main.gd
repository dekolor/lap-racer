extends Node3D

enum State { READY, PLAYING, OVER }

const CrystalScene := preload("res://crystal.tscn")
const EnemyScene := preload("res://enemy.tscn")

const PLAYER_START := Vector3(0, 0.5, 0)
const SPAWN_LIMIT := 10.5
const FALL_HEIGHT := -5.0
const CRYSTALS_PER_ENEMY := 4
const MAX_ENEMIES := 6
const RESTART_DELAY := 0.6
# How far the camera drifts with the player. Low, so the whole arena stays in view.
const CAMERA_FOLLOW := 0.1

var state := State.READY
var score := 0
var best := 0
var save_path := "user://best_score.save"
var crystal: Area3D
var camera_offset: Vector3

var _over_time := 0.0

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Camera
@onready var enemies: Node3D = $Enemies
@onready var score_label: Label = $HUD/Score
@onready var best_label: Label = $HUD/Best
@onready var message: Label = $HUD/Message


func _ready() -> void:
	camera_offset = camera.position
	best = _load_best()
	crystal = CrystalScene.instantiate()
	crystal.collected.connect(_on_crystal_collected)
	add_child(crystal)
	_place_crystal()
	_update_hud()
	message.text = "CRYSTAL DASH\n\nWASD or arrows to roll, Space to jump\nGrab crystals, dodge the red cubes, don't fall off\n\nPress Space to start"


func _process(delta: float) -> void:
	if state == State.OVER:
		_over_time += delta
	if state == State.PLAYING and player.position.y < FALL_HEIGHT:
		_game_over("You fell off!")
	var goal := Vector3(player.position.x, 0, player.position.z) * CAMERA_FOLLOW
	camera.position = camera.position.lerp(goal + camera_offset, 1.0 - exp(-6.0 * delta))


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("start"):
		return
	if state == State.READY or (state == State.OVER and _over_time > RESTART_DELAY):
		_start_game()


func _start_game() -> void:
	for enemy in enemies.get_children():
		enemy.queue_free()
	score = 0
	state = State.PLAYING
	message.hide()
	player.reset(PLAYER_START)
	player.active = true
	_place_crystal()
	_spawn_enemy()
	_update_hud()


func _game_over(reason: String) -> void:
	if state != State.PLAYING:
		return
	state = State.OVER
	_over_time = 0.0
	player.active = false
	for enemy in enemies.get_children():
		enemy.active = false
	var result := "Score: %d" % score
	if score > best:
		best = score
		_save_best()
		result = "New best: %d!" % score
	_update_hud()
	message.text = "%s\n\n%s\n\nPress Space to play again" % [reason, result]
	message.show()


func _on_crystal_collected() -> void:
	if state != State.PLAYING:
		return
	score += 1
	# Deferred because this runs inside a physics callback.
	_place_crystal.call_deferred()
	if score % CRYSTALS_PER_ENEMY == 0 and enemies.get_child_count() < MAX_ENEMIES:
		_spawn_enemy.call_deferred()
	for enemy in enemies.get_children():
		enemy.speed = _enemy_speed()
	_update_hud()


func _enemy_speed() -> float:
	return minf(4.0 + 0.12 * score, 6.8)


func _spawn_enemy() -> void:
	var enemy := EnemyScene.instantiate()
	enemy.target = player
	enemy.speed = _enemy_speed()
	enemy.position = _free_spot(9.0, 0.55)
	enemy.hit_player.connect(_game_over.bind("Caught!"))
	enemies.add_child(enemy)


func _place_crystal() -> void:
	crystal.position = _free_spot(5.0, 0.8)


## A random spot on the platform, clear of blocks and away from the player.
func _free_spot(min_player_distance: float, height: float) -> Vector3:
	var spot := Vector3.ZERO
	for attempt in 100:
		spot = Vector3(randf_range(-SPAWN_LIMIT, SPAWN_LIMIT), height, randf_range(-SPAWN_LIMIT, SPAWN_LIMIT))
		if _flat_distance(spot, player.position) < min_player_distance:
			continue
		var clear := true
		for block: Node3D in get_tree().get_nodes_in_group("blocks"):
			if _flat_distance(spot, block.position) < 2.6:
				clear = false
				break
		if clear:
			break
	return spot


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _update_hud() -> void:
	score_label.text = "Crystals: %d" % score
	best_label.text = "Best: %d" % best


func _load_best() -> int:
	if not FileAccess.file_exists(save_path):
		return 0
	var file := FileAccess.open(save_path, FileAccess.READ)
	return file.get_line().to_int() if file else 0


func _save_best() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file:
		file.store_line(str(best))
