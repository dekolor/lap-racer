extends Node3D

const HALF_WIDTH := 6.5
const KERB_WIDTH := 0.8

# Corners of the circuit as (x, z), in driving order. The first is the start line.
const CORNERS: Array[Vector2] = [
	Vector2(-60, 0), Vector2(-60, 45), Vector2(-38, 78), Vector2(2, 70), Vector2(20, 35),
	Vector2(52, 25), Vector2(88, 45), Vector2(116, 18), Vector2(102, -32), Vector2(62, -50),
	Vector2(25, -35), Vector2(-5, -62), Vector2(-38, -76), Vector2(-60, -45),
]

var curve := Curve3D.new()
var length := 0.0
var noise_texture: ImageTexture


func _ready() -> void:
	noise_texture = _make_noise(1, 0.012, 5)
	_build_curve()
	_build_road()
	_place_cones()


## Distance along the lap, from 0 at the start line up to length.
func progress_of(point: Vector3) -> float:
	return curve.get_closest_offset(Vector3(point.x, 0, point.z))


func distance_from_centre(point: Vector3) -> float:
	var flat := Vector3(point.x, 0, point.z)
	return flat.distance_to(curve.get_closest_point(flat))


## Position on the centre line, with +Z pointing in the driving direction.
func pose_at(offset: float) -> Transform3D:
	var here := curve.sample_baked(fposmod(offset, length))
	var direction := curve.sample_baked(fposmod(offset + 1.0, length)) - here
	return Transform3D(Basis(Vector3.UP, atan2(direction.x, direction.z)), here)


func _build_curve() -> void:
	curve.bake_interval = 1.0
	var count := CORNERS.size()
	for i in count:
		for step in 12:
			var p := CORNERS[i].cubic_interpolate(
				CORNERS[(i + 1) % count], CORNERS[i - 1], CORNERS[(i + 2) % count], step / 12.0)
			curve.add_point(Vector3(p.x, 0, p.y))
	curve.add_point(curve.get_point_position(0))
	length = curve.get_baked_length()


func _make_noise(noise_seed: int, frequency: float, octaves: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(512, 512)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _build_road() -> void:
	var road := ShaderMaterial.new()
	road.shader = preload("res://road.gdshader")
	road.set_shader_parameter("noise", noise_texture)
	_use_asphalt(road)
	road.set_shader_parameter("half_width", HALF_WIDTH)
	_ribbon([Vector2(-HALF_WIDTH, 0.03), Vector2(HALF_WIDTH, 0.03)], road)
	var kerb := ShaderMaterial.new()
	kerb.shader = preload("res://kerb.gdshader")
	kerb.set_shader_parameter("noise", noise_texture)
	_use_asphalt(kerb)
	var outer := HALF_WIDTH + KERB_WIDTH
	for side: float in [-1.0, 1.0]:
		_ribbon([Vector2(HALF_WIDTH * side, 0.03), Vector2((HALF_WIDTH + 0.5) * side, 0.075),
			Vector2(outer * side, 0.06), Vector2((outer + 0.1) * side, -0.02)], kerb)



func _use_asphalt(material: ShaderMaterial) -> void:
	material.set_shader_parameter("asphalt_colour", preload("res://assets/asphalt_track/asphalt_track_diffuse_2k.jpg"))
	material.set_shader_parameter("asphalt_normal", preload("res://assets/asphalt_track/asphalt_track_nor_gl_2k.jpg"))
	material.set_shader_parameter("asphalt_arm", preload("res://assets/asphalt_track/asphalt_track_arm_2k.jpg"))


## Sweeps a cross-section, given as (sideways, height), around the lap.
func _ribbon(profile: Array[Vector2], material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces := int(length)
	for i in pieces:
		var from := length * i / pieces
		var to := length * (i + 1) / pieces
		var a := pose_at(from)
		var b := pose_at(to)
		for j in profile.size() - 1:
			var p := profile[j]
			var q := profile[j + 1]
			var points: Array[Vector3] = [
				a * Vector3(p.x, p.y, 0), a * Vector3(q.x, q.y, 0), b * Vector3(q.x, q.y, 0), b * Vector3(p.x, p.y, 0)]
			var uvs: Array[Vector2] = [Vector2(p.x, from), Vector2(q.x, from), Vector2(q.x, to), Vector2(p.x, to)]
			var slope := (q - p).normalized() * signf(q.x - p.x)
			# Keep the same face up on both sides of the road.
			for index: int in ([0, 1, 2, 0, 2, 3] if q.x > p.x else [2, 1, 0, 3, 2, 0]):
				st.set_normal((a.basis * Vector3(-slope.y, slope.x, 0)).normalized())
				st.set_uv(uvs[index])
				st.add_vertex(points[index])
	st.generate_tangents()
	st.set_material(material)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)



## Orange road cone with a rubber foot and a reflective sleeve.
func _cone_mesh() -> ArrayMesh:
	var orange := StandardMaterial3D.new()
	orange.albedo_color = Color(0.85, 0.16, 0.02)
	orange.roughness = 0.5
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.75, 0.75, 0.73)
	white.roughness = 0.35
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.03, 0.03, 0.03)
	var mesh := ArrayMesh.new()
	# Each part is (bottom, top, radius at the bottom, radius at the top).
	var parts := [[-0.41, 0.0, 0.17, 0.115, orange], [0.0, 0.2, 0.118, 0.092, white], [0.2, 0.45, 0.09, 0.055, orange]]
	for part: Array in parts:
		var piece := CylinderMesh.new()
		piece.height = part[1] - part[0]
		piece.bottom_radius = part[2]
		piece.top_radius = part[3]
		piece.radial_segments = 24
		_add_part(mesh, piece, (part[0] + part[1]) / 2.0, part[4])
	var foot := BoxMesh.new()
	foot.size = Vector3(0.48, 0.05, 0.48)
	_add_part(mesh, foot, -0.43, black)
	return mesh


func _add_part(mesh: ArrayMesh, piece: PrimitiveMesh, height: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.append_from(piece, 0, Transform3D(Basis(), Vector3(0, height, 0)))
	st.set_material(material)
	st.commit(mesh)


## Light cones along the kerbs that go flying when hit.
func _place_cones() -> void:
	var mesh := _cone_mesh()
	var shape := CylinderShape3D.new()
	shape.radius = 0.25
	shape.height = 0.9
	for i in 24:
		var pose := pose_at(length * (i + 0.5) / 24.0)
		var cone := RigidBody3D.new()
		cone.mass = 4.0
		cone.position = pose * Vector3((HALF_WIDTH + 1.4) * (1 if i % 2 == 0 else -1), 0.46, 0)
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		cone.add_child(visual)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		cone.add_child(collider)
		add_child(cone)
