extends Camera3D

const BrowserLook := preload("res://browser_look.gd")
const HEIGHT := 1.9
const DISTANCE_SLOW := 5.3
const DISTANCE_FAST := 6.3
const FOV_SLOW := 55.0
const FOV_FAST := 75.0
const TURN_RATE := 6.5
const PUSH_PER_ACCELERATION := 0.06
const LEAN_PER_ACCELERATION := 0.0022
const GROUND_CLEARANCE := 0.45
const SHAKE_ROAD := Vector3(0.012, 0.0012, 8.0)
const SHAKE_KERB := Vector3(0.035, 0.004, 13.0)
const SHAKE_GRASS := Vector3(0.05, 0.005, 9.0)
const SHAKE_HIT := Vector2(0.08, 0.012)
const JOLT_STIFFNESS := 170.0
const JOLT_DAMPING := 15.0

var _heading := 0.0
var _pace := 0.0
var _push := 0.0
var _lean := 0.0
var _shake := Vector3.ZERO
var _shake_time := 0.0
var _hit := 0.0
var _jolt := Vector3.ZERO
var _jolt_speed := Vector3.ZERO
var _before := Transform3D.IDENTITY
var _wobble := FastNoiseLite.new()
var _blur: Object

@onready var car: VehicleBody3D = $"../Car"
@onready var track: Node3D = $"../Track"
@onready var scenery: Node3D = $"../Scenery"


func _ready() -> void:
	_wobble.frequency = 1.0
	_wobble.fractal_type = FastNoiseLite.FRACTAL_NONE
	if BrowserLook.active():
		if not BrowserLook.light():
			_blur = load("res://browser_motion_blur.gd").new()
			add_child(_blur)
	else:
		_blur = load("res://motion_blur.gd").new()
		compositor = Compositor.new()
		compositor.compositor_effects = [_blur]
	car.bumped.connect(_on_bumped)


func snap() -> void:
	var pose := car.get_global_transform_interpolated()
	_heading = _aim(pose)
	_push = 0.0
	_lean = 0.0
	_hit = 0.0
	_jolt = Vector3.ZERO
	_jolt_speed = Vector3.ZERO
	_before = _steady(pose)
	global_transform = _before


func preview(pose: Transform3D) -> void:
	global_transform = pose
	if _blur:
		_blur.expose(pose, pose.translated_local(Vector3(0, 0, 0.4)), car.global_transform, self, 1.0 / 60.0)


func follow(delta: float) -> void:
	var pose := car.get_global_transform_interpolated()
	_heading = lerp_angle(_heading, _aim(pose), 1.0 - exp(-TURN_RATE * delta))
	_pace = lerpf(_pace, clampf(absf(car.speed) / car.TOP_SPEED, 0.0, 1.0), 1.0 - exp(-5.0 * delta))
	_push = lerpf(_push, clampf(car.acceleration.z * PUSH_PER_ACCELERATION, -0.75, 0.6), 1.0 - exp(-3.5 * delta))
	_lean = lerpf(_lean, clampf(car.acceleration.x * LEAN_PER_ACCELERATION, -0.045, 0.045), 1.0 - exp(-3.0 * delta))
	fov = lerpf(FOV_SLOW, FOV_FAST, _pace)

	var steady := _steady(pose)
	global_transform = steady
	_add_shaking(delta)
	var jumped := steady.origin.distance_to(_before.origin) > 8.0
	if _blur:
		_blur.expose(steady, steady if jumped else _before, pose, self, delta)
	_before = steady


func _aim(pose: Transform3D) -> float:
	var heading := atan2(pose.basis.z.x, pose.basis.z.z)
	if car.speed > 5.0:
		var travel := atan2(car.linear_velocity.x, car.linear_velocity.z)
		heading += clampf(angle_difference(heading, travel), -0.6, 0.6) * 0.35
	return heading


func _steady(pose: Transform3D) -> Transform3D:
	var behind := Vector3(sin(_heading), 0, cos(_heading))
	var spot := pose.origin - behind * (lerpf(DISTANCE_SLOW, DISTANCE_FAST, _pace) + _push) + Vector3.UP * HEIGHT
	spot.y = maxf(spot.y, _lowest(spot))
	var ahead := Vector3(pose.basis.z.x, 0, pose.basis.z.z).normalized()
	var target := pose.origin + ahead * 3.0 + Vector3.UP * 0.95
	return Transform3D(Basis.looking_at(target - spot), spot).rotated_local(Vector3.BACK, _lean)


func _lowest(spot: Vector3) -> float:
	return scenery.ground_height(spot.x, spot.z) + GROUND_CLEARANCE


func _add_shaking(delta: float) -> void:
	var ground := SHAKE_ROAD
	var rough := _pace * _pace
	if car.off_road:
		ground = SHAKE_GRASS
		rough = minf(_pace * 2.5, 1.0)
	elif absf(track.distance_from_centre(car.global_position) - track.HALF_WIDTH - 0.4) < 1.3:
		ground = SHAKE_KERB
		rough = minf(_pace * 1.5, 1.0)
	_shake = _shake.lerp(Vector3(ground.x * rough, ground.y * rough, ground.z), 1.0 - exp(-10.0 * delta))
	_shake_time += _shake.z * delta
	_hit *= exp(-4.0 * delta)
	var size := _shake.x + SHAKE_HIT.x * _hit
	var turn := _shake.y + SHAKE_HIT.y * _hit

	var step := minf(delta, 1.0 / 30.0)
	_jolt_speed += (-_jolt * JOLT_STIFFNESS - _jolt_speed * JOLT_DAMPING) * step
	_jolt += _jolt_speed * step

	global_position += _jolt + global_basis * Vector3(_wobbling(0) * 0.6, _wobbling(1), 0) * size
	global_position.y = maxf(global_position.y, _lowest(global_position))
	rotate_object_local(Vector3.RIGHT, _wobbling(2) * turn)
	rotate_object_local(Vector3.BACK, _wobbling(3) * turn)


func _wobbling(which: int) -> float:
	return _wobble.get_noise_2d(_shake_time, which * 37.0)


func _on_bumped(change: Vector3) -> void:
	_jolt_speed = (_jolt_speed - change * 0.4).limit_length(4.0)
	_hit = minf(_hit + change.length() / 8.0, 1.0)
