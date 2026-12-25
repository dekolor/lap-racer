extends VehicleBody3D

signal bumped(change: Vector3)

const ENGINE_FORCE := 1900.0
const REVERSE_FORCE := 1100.0
const TOP_SPEED := 42.0
const REVERSE_SPEED := 10.0
const GRASS_SPEED := 16.0
const BRAKE_FORCE := 28.0
const HANDBRAKE_FORCE := 18.0
const GRIP := 1.8
const HANDBRAKE_GRIP := 0.9
const STEER_SLOW := 0.5
const STEER_FAST := 0.09
const STEER_RATE := 2.2

const BUMP_ACCELERATION := 45.0

var speed := 0.0
var off_road := false
var acceleration := Vector3.ZERO
var slip: Array[float] = [0.0, 0.0, 0.0, 0.0]

var _last_velocity := Vector3.ZERO
var _locked_front := 0.0
var _locked_rear := 0.0

@onready var wheels: Array[VehicleWheel3D] = [$FrontLeft, $FrontRight, $RearLeft, $RearRight]
@onready var rear_wheels: Array[VehicleWheel3D] = [$RearLeft, $RearRight]
@onready var brake_material: StandardMaterial3D = $Body.brake_material
@onready var engine_sound: AudioStreamPlayer = $EngineSound


func _ready() -> void:
	engine_sound.stream = _make_engine_loop()
	engine_sound.play()


func _physics_process(delta: float) -> void:
	speed = linear_velocity.dot(global_basis.z)
	var forward := Input.get_action_strength("accelerate")
	var back := Input.get_action_strength("brake")
	var handbrake := Input.is_action_pressed("handbrake")
	var top := GRASS_SPEED if off_road else TOP_SPEED

	var force := 0.0
	var braking := 1.0
	if forward > 0.0:
		braking = BRAKE_FORCE if speed < -1.0 else 0.0
		force = ENGINE_FORCE * forward * clampf(1.0 - speed / top, 0.0, 1.0)
	elif back > 0.0:
		if speed > 1.0:
			braking = BRAKE_FORCE * back
		else:
			braking = 0.0
			force = -REVERSE_FORCE * back * clampf(1.0 + speed / REVERSE_SPEED, 0.0, 1.0)
	engine_force = force
	brake = braking
	linear_damp = 0.7 if off_road and absf(speed) > GRASS_SPEED else 0.03

	for wheel in rear_wheels:
		wheel.wheel_friction_slip = HANDBRAKE_GRIP if handbrake else GRIP
		if handbrake:
			wheel.brake = HANDBRAKE_FORCE

	var limit := lerpf(STEER_SLOW, STEER_FAST, clampf(absf(speed) / TOP_SPEED, 0.0, 1.0) ** 0.6)
	var steer := Input.get_axis("steer_right", "steer_left")
	steering = move_toward(steering, steer * limit, STEER_RATE * delta)

	brake_material.emission_energy_multiplier = 3.0 if braking > 1.0 or handbrake else 0.7
	engine_sound.pitch_scale = 0.8 + 1.9 * clampf(absf(speed) / TOP_SPEED, 0.0, 1.0) + 0.25 * forward
	engine_sound.volume_db = lerpf(-24.0, -17.0, forward)

	_read_motion(delta)
	_read_slip(delta, braking >= BRAKE_FORCE * 0.9, handbrake)


func _read_motion(delta: float) -> void:
	var change := linear_velocity - _last_velocity
	_last_velocity = linear_velocity
	if change.length() > BUMP_ACCELERATION * delta:
		bumped.emit(change)
	var push := (global_basis.inverse() * change / delta).limit_length(20.0)
	acceleration = acceleration.lerp(push, 1.0 - exp(-12.0 * delta))


func _read_slip(delta: float, hard_braking: bool, handbrake: bool) -> void:
	var moving := absf(speed) > 4.0
	_locked_front = move_toward(_locked_front, 0.45 if hard_braking and moving else 0.0, 3.0 * delta)
	_locked_rear = move_toward(_locked_rear, 0.8 if handbrake and moving else _locked_front, 5.0 * delta)
	for i in 4:
		var wheel := wheels[i]
		var axle := global_basis.x.rotated(global_basis.y, steering if i < 2 else 0.0)
		var travel := linear_velocity + angular_velocity.cross(wheel.global_position - global_position)
		var sideways := smoothstep(1.5, 8.0, absf(travel.dot(axle)))
		slip[i] = maxf(sideways, _locked_front if i < 2 else _locked_rear) if wheel.is_in_contact() else 0.0


func place_at(where: Transform3D) -> void:
	global_transform = where
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0
	_last_velocity = Vector3.ZERO
	acceleration = Vector3.ZERO
	reset_physics_interpolation()


func _make_engine_loop() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	for i in rate:
		var t := float(i) / rate
		var value := 0.0
		for harmonic: int in [1, 2, 3, 4, 6]:
			value += sin(TAU * 60.0 * harmonic * t) / harmonic
		value *= 0.75 + 0.25 * sin(TAU * 30.0 * t)
		data.encode_s16(i * 2, int(clampf(value * 0.4, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = rate
	return stream
