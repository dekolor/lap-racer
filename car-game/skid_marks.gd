extends MultiMeshInstance3D

const MOST := 1600
const PIECE_METRES := 0.4
const HALF_TYRE := 0.12
const FADE_SECONDS := 45.0
const CLOCK_SECONDS := 128.0
const HEIGHT_ABOVE_ROAD := 0.006

var _now := 0.0
var _tick := 0
var _newest := 0
var _born := PackedFloat32Array()
var _trails: Array[Dictionary] = [{}, {}, {}, {}]
var _material := ShaderMaterial.new()

@onready var car: VehicleBody3D = $"../Car"
@onready var track: Node3D = $"../Track"


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-400, -1, -400), Vector3(800, 3, 800))
	_material.shader = preload("res://skid.gdshader")
	_material.set_shader_parameter("noise", track.noise_texture)
	_material.set_shader_parameter("clock_length", CLOCK_SECONDS)
	_material.set_shader_parameter("life", FADE_SECONDS)
	_material.set_shader_parameter("most", MOST)
	_born.resize(MOST)
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_custom_data = true
	pieces.mesh = _corner_mesh()
	pieces.instance_count = MOST
	multimesh = pieces
	for i in MOST:
		_hide_piece(i)


func _physics_process(delta: float) -> void:
	_now += delta
	_tick += 1
	for i in 4:
		_follow_tyre(i)
	var old := _tick % MOST
	if _now - _born[old] > FADE_SECONDS:
		_hide_piece(old)
	_material.set_shader_parameter("now", fmod(_now, CLOCK_SECONDS))
	_material.set_shader_parameter("newest", _newest)


func _follow_tyre(i: int) -> void:
	var strength: float = car.slip[i] * 0.85
	var trail := _trails[i]
	if strength < 0.04 or car.off_road:
		trail.clear()
		return
	var point: Vector3 = car.wheels[i].get_contact_point()
	var going := Vector3(car.linear_velocity.x, 0, car.linear_velocity.z).normalized()
	var across := going.cross(Vector3.UP) * HALF_TYRE
	var left := _on_surface(point - across)
	var right := _on_surface(point + across)
	if trail.is_empty() or trail.point.distance_to(point) > 3.0:
		_trails[i] = {"point": point, "left": left, "right": right, "strength": 0.0, "along": 0.0, "slot": _take_slot()}
		return
	var corners := Basis(trail.right - trail.left, left - trail.left, right - trail.left)
	multimesh.set_instance_transform(trail.slot, Transform3D(corners, trail.left))
	multimesh.set_instance_custom_data(trail.slot, Color(trail.strength, strength, fmod(_now, CLOCK_SECONDS), trail.along))
	_born[trail.slot] = _now
	if trail.point.distance_to(point) >= PIECE_METRES:
		trail.point = point
		trail.left = left
		trail.right = right
		trail.strength = strength
		trail.along = fmod(trail.along + PIECE_METRES, 100.0)
		trail.slot = _take_slot()


func _take_slot() -> int:
	_newest = (_newest + 1) % MOST
	_hide_piece(_newest)
	_born[_newest] = _now
	return _newest


func _hide_piece(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	multimesh.set_instance_custom_data(i, Color(0, 0, 0, 0))


func _on_surface(point: Vector3) -> Vector3:
	var past_edge: float = track.distance_from_centre(point) - track.HALF_WIDTH
	var height := lerpf(0.03, 0.075, clampf(past_edge / 0.5, 0.0, 1.0)) if past_edge < 0.9 else 0.03
	return Vector3(point.x, height + HEIGHT_ABOVE_ROAD, point.z)


func _corner_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners: Array[Vector3] = [Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]
	for i in 4:
		st.set_uv(uvs[i])
		st.set_normal(Vector3.UP)
		st.add_vertex(corners[i])
	for index: int in [0, 1, 2, 1, 3, 2]:
		st.add_index(index)
	st.set_material(_material)
	return st.commit()
