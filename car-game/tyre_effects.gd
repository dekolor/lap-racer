extends Node3D

const BrowserLook := preload("res://browser_look.gd")
const SMOKE := Color(0.8, 0.8, 0.82)
const DUST := Color(0.44, 0.38, 0.28)

var _noise: ImageTexture
var _smoke: Array[GPUParticles3D] = []
var _dust: Array[GPUParticles3D] = []
var _clods: Array[GPUParticles3D] = []
var _last_position := Vector3.ZERO

@onready var car: VehicleBody3D = get_parent()
@onready var tyres: Array[VehicleWheel3D] = [$"../RearLeft", $"../RearRight"]


func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	_noise = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	for tyre in tyres:
		var ground := tyre.position + Vector3(0, -0.42, -0.1)
		_smoke.append(_puffs(ground, SMOKE, 150, 2.4, 3.2, 0.55))
		_dust.append(_puffs(ground, DUST, 80, 1.8, 2.6, 0.6))
		_clods.append(_make_clods(ground))


func _physics_process(_delta: float) -> void:
	var jumped := car.global_position.distance_to(_last_position) > 2.0
	_last_position = car.global_position
	if jumped:
		for particles: GPUParticles3D in _smoke + _dust + _clods:
			particles.restart()
			particles.emitting = false
		return
	var pace := clampf((absf(car.speed) - 3.0) / 12.0, 0.0, 1.0)
	for i in 2:
		var slip: float = car.slip[i + 2]
		var churn := pace * (0.55 + 0.45 * slip) if car.off_road and tyres[i].is_in_contact() else 0.0
		_set_amount(_smoke[i], 0.0 if car.off_road else smoothstep(0.2, 1.0, slip))
		_set_amount(_dust[i], churn)
		_set_amount(_clods[i], churn)


func _set_amount(particles: GPUParticles3D, amount: float) -> void:
	particles.emitting = amount > 0.02
	if particles.emitting:
		particles.amount_ratio = amount * (0.5 if BrowserLook.light() else 1.0)


func _puffs(at: Vector3, tint: Color, amount: int, life: float, size: float, thickness: float) -> GPUParticles3D:
	var material := ShaderMaterial.new()
	material.shader = preload("res://smoke.gdshader")
	material.set_shader_parameter("noise", _noise)
	material.set_shader_parameter("tint", tint)
	var quad := QuadMesh.new()
	quad.material = material
	var process := _flight(Vector3(0, 0.6, -0.4), 45.0, Vector2(0.4, 1.5), 0.22)
	process.gravity = Vector3(0.25, 0.45, 0.1)
	process.damping_min = 0.4
	process.damping_max = 0.9
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -22.0
	process.angular_velocity_max = 22.0
	process.scale_min = size * 0.6
	process.scale_max = size
	var growth := Curve.new()
	for point: Vector2 in [Vector2(0, 0.25), Vector2(0.2, 0.55), Vector2(1, 1)]:
		growth.add_point(point)
	var growth_texture := CurveTexture.new()
	growth_texture.curve = growth
	process.scale_curve = growth_texture
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.06
	process.color_ramp = _ramp([0.0, 0.06, 0.3, 1.0],
		[Color(1, 1, 1, 0), Color(1, 1, 1, thickness), Color(1, 1, 1, thickness * 0.6), Color(1, 1, 1, 0)])
	return _emitter(at, amount, life, quad, process)


func _make_clods(at: Vector3) -> GPUParticles3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	var bit := BoxMesh.new()
	bit.size = Vector3(0.016, 0.055, 0.008)
	bit.material = material
	var process := _flight(Vector3(0, 0.8, -1.0), 24.0, Vector2(2.0, 6.5), 0.4)
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.4
	process.scale_max = 1.5
	process.particle_flag_align_y = true
	process.color_initial_ramp = _ramp([0.0, 0.5, 1.0],
		[Color(0.16, 0.11, 0.07), Color(0.27, 0.2, 0.12), Color(0.27, 0.36, 0.1)])
	return _emitter(at, 240, 0.9, bit, process)


func _flight(direction: Vector3, spread: float, speed: Vector2, carried: float) -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.12
	process.direction = direction
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.inherit_velocity_ratio = carried
	return process


func _ramp(offsets: PackedFloat32Array, colours: PackedColorArray) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colours
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


func _emitter(at: Vector3, amount: int, life: float, mesh: Mesh, process: ParticleProcessMaterial) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.position = at
	particles.amount = amount
	particles.lifetime = life
	particles.fixed_fps = 60
	particles.process_material = process
	particles.draw_pass_1 = mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-90, -10, -90), Vector3(180, 25, 180))
	particles.emitting = false
	add_child(particles)
	return particles
