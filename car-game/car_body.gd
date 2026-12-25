extends Node3D

const MODEL := preload("res://assets/car_concept/CarConcept.glb")
const RIDE_HEIGHT := 0.11
const AXLE_SHIFT := -0.087
const PAINT := Color(0.52, 0.008, 0.012)
const ROLL := 0.0017
const PITCH_BRAKING := 0.0016
const PITCH_POWER := 0.0032
const SPRING := 95.0
const DAMPING := 11.0
const PIVOT_HEIGHT := 0.35

var brake_material := StandardMaterial3D.new()

var _materials := {}
var _calipers := {}
var _shell := Node3D.new()
var _tilt := Vector2.ZERO
var _tilt_speed := Vector2.ZERO


func _ready() -> void:
	_make_materials()
	var model := MODEL.instantiate() as Node3D
	_shell.position.y = PIVOT_HEIGHT
	add_child(_shell)
	model.position = Vector3(0, RIDE_HEIGHT - PIVOT_HEIGHT, AXLE_SHIFT)
	_shell.add_child(model)
	for part: String in ["License Plate", "InteriorSteeringEmblem"]:
		(model.find_child(part, true, false) as Node3D).hide()
	var wheels := {"WheelFrontL": "FrontLeft", "WheelFrontR": "FrontRight", "WheelRearL": "RearLeft", "WheelRearR": "RearRight"}
	for id: String in wheels:
		_mount_wheel(model.find_child(id, true, false), get_parent().get_node(wheels[id] as String))
	for mesh: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
		_dress(mesh)


func _physics_process(delta: float) -> void:
	var push: Vector3 = get_parent().acceleration
	var pitch := -push.z * (PITCH_POWER if push.z > 0.0 else PITCH_BRAKING)
	_tilt_speed += ((Vector2(pitch, push.x * ROLL) - _tilt) * SPRING - _tilt_speed * DAMPING) * delta
	_tilt += _tilt_speed * delta
	_shell.rotation = Vector3(_tilt.x, 0, _tilt.y)


func _process(_delta: float) -> void:
	for wheel: VehicleWheel3D in _calipers:
		var turn: float = get_parent().steering if wheel.use_as_steering else 0.0
		_calipers[wheel].transform = Transform3D(Basis(Vector3.UP, turn), wheel.position)


func _mount_wheel(source: Node3D, wheel: VehicleWheel3D) -> void:
	for part: MeshInstance3D in source.get_children():
		part.owner = null
		source.remove_child(part)
		if "BrakePad" in part.name:
			var caliper := Node3D.new()
			add_child(caliper)
			caliper.add_child(part)
			var middle := part.get_aabb().get_center()
			var goal := atan2(0.35, -signf(wheel.position.z))
			var angle := atan2(middle.y, middle.z) - goal
			part.transform = Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO)
			_calipers[wheel] = caliper
		else:
			part.transform = Transform3D.IDENTITY
			wheel.add_child(part)


func _simple(colour: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = metallic
	material.roughness = roughness
	return material


func _painted(colour: Color, metallic: float, roughness: float, flakes: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://paint.gdshader")
	material.set_shader_parameter("base", colour)
	material.set_shader_parameter("metallic", metallic)
	material.set_shader_parameter("roughness", roughness)
	material.set_shader_parameter("lacquer", lerpf(0.35, 1.0, flakes))
	material.set_shader_parameter("flakes", flakes)
	return material


func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var material := _simple(colour * 0.3, 0.0, 0.2)
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = energy
	return material


func _make_materials() -> void:
	var paint := _painted(PAINT, 0.3, 0.34, 1.0)
	var trim := _painted(Color(0.045, 0.047, 0.052), 0.1, 0.42, 0.0)
	var glass := _simple(Color(0.008, 0.011, 0.013, 0.8), 0.0, 0.02)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic_specular = 0.75
	brake_material.albedo_color = Color(0.25, 0.0, 0.0)
	brake_material.roughness = 0.2
	brake_material.emission_enabled = true
	brake_material.emission = Color(1.0, 0.02, 0.01)
	_materials = {
		"Paint 1 Carmine": paint,
		"Paint 2 Carmine": trim,
		"Glass": glass,
		"Brakelight": brake_material,
		"Headlight": _glow(Color(0.85, 0.93, 1.0), 4.0),
		"Signallight": _simple(Color(0.35, 0.12, 0.0), 0.0, 0.2),
		"Mirror": _simple(Color(0.9, 0.9, 0.9), 1.0, 0.02),
		"Rim1": _simple(Color(0.16, 0.165, 0.175), 0.9, 0.32),
		"Rim2": _simple(Color(0.7, 0.71, 0.73), 1.0, 0.18),
		"Brake": _simple(Color(0.6, 0.02, 0.01), 0.3, 0.3),
		"Tireside": _simple(Color(0.022, 0.022, 0.023), 0.0, 0.75),
		"material_2": _simple(Color(0.016, 0.016, 0.017), 0.0, 0.6),
		"Hardware": _simple(Color(0.4, 0.4, 0.42), 1.0, 0.4),
	}


func _dress(mesh: MeshInstance3D) -> void:
	mesh.layers = 2
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(surface)
		if material and _materials.has(material.resource_name):
			mesh.set_surface_override_material(surface, _materials[material.resource_name])
