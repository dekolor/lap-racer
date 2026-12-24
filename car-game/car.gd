extends VehicleBody3D

# Handling. These are the numbers to change to make the car feel different.
const ENGINE_FORCE := 1900.0
const REVERSE_FORCE := 1100.0
const TOP_SPEED := 42.0  # metres per second; multiply by 3.6 for km/h
const REVERSE_SPEED := 10.0
const GRASS_SPEED := 16.0
const BRAKE_FORCE := 28.0
const HANDBRAKE_FORCE := 18.0
const GRIP := 1.8
const HANDBRAKE_GRIP := 0.9
const STEER_SLOW := 0.5  # steering angle in radians when crawling
const STEER_FAST := 0.09  # and at top speed
const STEER_RATE := 2.2

var speed := 0.0
var off_road := false
var smoke: Array[GPUParticles3D] = []

@onready var rear_wheels: Array[VehicleWheel3D] = [$RearLeft, $RearRight]
@onready var brake_material: StandardMaterial3D = $Body.brake_material
@onready var engine_sound: AudioStreamPlayer = $EngineSound


func _ready() -> void:
	engine_sound.stream = _make_engine_loop()
	engine_sound.play()
	for wheel in rear_wheels:
		smoke.append(_make_smoke(wheel))


func _physics_process(delta: float) -> void:
	speed = linear_velocity.dot(global_basis.z)
	var forward := Input.get_action_strength("accelerate")
	var back := Input.get_action_strength("brake")
	var handbrake := Input.is_action_pressed("handbrake")
	var top := GRASS_SPEED if off_road else TOP_SPEED

	var force := 0.0
	var braking := 1.0  # gentle slowdown when coasting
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
	var sliding := absf(linear_velocity.dot(global_basis.x)) > 2.5 or (handbrake and absf(speed) > 4.0)
	for i in smoke.size():
		smoke[i].emitting = rear_wheels[i].is_in_contact() and (sliding or (off_road and absf(speed) > 6.0))
	engine_sound.pitch_scale = 0.8 + 1.9 * clampf(absf(speed) / TOP_SPEED, 0.0, 1.0) + 0.25 * forward
	engine_sound.volume_db = lerpf(-24.0, -17.0, forward)


func place_at(where: Transform3D) -> void:
	global_transform = where
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steering = 0.0
	reset_physics_interpolation()


## A short looping engine hum, generated so the game needs no audio files.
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


## Soft puffs from a rear tyre, for slides and driving on grass.
func _make_smoke(wheel: VehicleWheel3D) -> GPUParticles3D:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.5))
	fade.set_color(1, Color(1, 1, 1, 0))
	var puff := GradientTexture2D.new()
	puff.gradient = fade
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_texture = puff
	material.albedo_color = Color(0.85, 0.83, 0.8, 0.4)
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.roughness = 1.0
	var quad := QuadMesh.new()
	quad.material = material
	var life := Gradient.new()
	life.set_color(0, Color(1, 1, 1, 0.8))
	life.set_color(1, Color(1, 1, 1, 0))
	var life_texture := GradientTexture1D.new()
	life_texture.gradient = life
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.25))
	growth.add_point(Vector2(1, 1))
	var growth_texture := CurveTexture.new()
	growth_texture.curve = growth
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 40.0
	process.initial_velocity_min = 0.4
	process.initial_velocity_max = 1.4
	process.gravity = Vector3(0, 0.5, 0)
	process.scale_min = 1.4
	process.scale_max = 2.4
	process.scale_curve = growth_texture
	process.color_ramp = life_texture
	var particles := GPUParticles3D.new()
	particles.amount = 48
	particles.lifetime = 1.3
	particles.process_material = process
	particles.draw_pass_1 = quad
	particles.emitting = false
	particles.position = wheel.position + Vector3(0, -0.4, 0)
	add_child(particles)
	return particles
