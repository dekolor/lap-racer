extends Node3D

const SECTORS := 12
const START_OFFSET := -10.0
const FLIP_RESET_TIME := 1.5

var save_path := "user://best_lap.save"
var lap := 0
var lap_time := 0.0
var last_time := 0.0
var best_time := 0.0
var next_sector := 0

var _flipped_for := 0.0
var _message_for := 0.0

@onready var car: VehicleBody3D = $Car
@onready var track: Node3D = $Track
@onready var camera: Camera3D = $Camera
@onready var speed_label: Label = $HUD/Speed
@onready var times_label: Label = $HUD/Times
@onready var message: Label = $HUD/Message


func _enter_tree() -> void:
	# Silent until the player turns sound on with M.
	AudioServer.set_bus_mute(0, true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_sound"):
		AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
	elif event.is_action_pressed("fullscreen"):
		var full := get_window().mode == Window.MODE_FULLSCREEN
		get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN


func _ready() -> void:
	best_time = _load_best()
	car.place_at(track.pose_at(START_OFFSET).translated(Vector3.UP * 0.1))
	_move_camera(1.0)
	_show_message("Hold W or Up to drive\nCross the line to start the clock", 6.0)


func _physics_process(delta: float) -> void:
	var from_centre: float = track.distance_from_centre(car.global_position)
	car.off_road = from_centre > track.HALF_WIDTH + track.KERB_WIDTH
	if lap > 0:
		lap_time += delta
	if from_centre < 12.0:
		_check_sector()

	_flipped_for = _flipped_for + delta if car.global_basis.y.y < 0.3 else 0.0
	if _flipped_for > FLIP_RESET_TIME or Input.is_action_just_pressed("reset_car"):
		_reset_car()


func _process(delta: float) -> void:
	_move_camera(1.0 - exp(-7.0 * delta))
	speed_label.text = "%d km/h" % roundi(absf(car.speed) * 3.6)
	times_label.text = "Lap %d\nTime  %s\nLast   %s\nBest   %s" % [
		lap, _format(lap_time), _format(last_time), _format(best_time)]
	_message_for -= delta
	message.visible = _message_for > 0.0


## The sectors must be passed in order, so cutting across the grass doesn't count as a lap.
func _check_sector() -> void:
	var sector := int(track.progress_of(car.global_position) / track.length * SECTORS) % SECTORS
	if sector != next_sector:
		return
	next_sector = (next_sector + 1) % SECTORS
	if sector == 0:
		_cross_line()


func _cross_line() -> void:
	if lap > 0:
		last_time = lap_time
		if best_time == 0.0 or lap_time < best_time:
			best_time = lap_time
			_save_best()
			_show_message("New best lap!\n%s" % _format(lap_time), 4.0)
		else:
			_show_message("Lap time\n%s" % _format(lap_time), 4.0)
	else:
		_show_message("Go!", 1.5)
	lap += 1
	lap_time = 0.0


func _reset_car() -> void:
	_flipped_for = 0.0
	# Before the clock starts, go back to the grid rather than the nearest bit of road.
	var offset: float = track.progress_of(car.global_position) if lap > 0 else START_OFFSET
	car.place_at(track.pose_at(offset).translated(Vector3.UP * 0.1))
	_move_camera(1.0)


func _move_camera(weight: float) -> void:
	var pose := car.get_global_transform_interpolated()
	var ahead := Vector3(pose.basis.z.x, 0, pose.basis.z.z).normalized()
	var goal := pose.origin - ahead * 5.4 + Vector3.UP * 1.95
	camera.global_position = camera.global_position.lerp(goal, weight)
	camera.look_at(pose.origin + ahead * 3.0 + Vector3.UP * 0.95)
	camera.fov = lerpf(56.0, 72.0, clampf(absf(car.speed) / car.TOP_SPEED, 0.0, 1.0))


func _show_message(text: String, seconds: float) -> void:
	message.text = text
	_message_for = seconds


func _format(seconds: float) -> String:
	if seconds <= 0.0:
		return "-:--.--"
	var hundredths := int(seconds * 100.0)
	return "%d:%02d.%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]


func _load_best() -> float:
	if not FileAccess.file_exists(save_path):
		return 0.0
	var file := FileAccess.open(save_path, FileAccess.READ)
	return file.get_line().to_float() if file else 0.0


func _save_best() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file:
		file.store_line(str(best_time))
