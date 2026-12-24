extends Node3D
## Everything around the track: hills, grass, trees, barriers, signs and the grandstand.

const RAIL_OFFSET := -11.0  # the outside of the circuit
const TYRE_FACE := -10.15
const NEAR_TREES := 42.0  # full detail up to here
const FAR_TREES := 125.0  # flat pictures beyond here
const GRASS_REACH := 27.0
const GRASS_PER_METRE := 140
const CENTRE := Vector2(28, 0)

var hills := FastNoiseLite.new()
var random := RandomNumberGenerator.new()

@onready var track: Node3D = get_parent().get_node("Track")


func _ready() -> void:
	random.seed = 7
	hills.seed = 3
	hills.frequency = 0.0032
	hills.fractal_octaves = 5
	_build_terrain()
	_build_grass()
	_build_trees()
	_build_bushes()
	_build_rail()
	_build_tyre_walls()
	_build_pit_wall()
	_build_gantry()
	_build_boards()
	_build_grandstand()
	_build_reflections()


## Flat around the circuit, rising to hills further out.
func ground_height(x: float, z: float) -> float:
	var away := Vector2(x, z).distance_to(CENTRE)
	var rise := smoothstep(175.0, 620.0, away)
	return rise * (38.0 + 95.0 * (hills.get_noise_2d(x, z) + 0.25)) + smoothstep(500.0, 1150.0, away) * 70.0


## Above 0 where the hills are wooded.
func _woods(x: float, z: float) -> float:
	return hills.get_noise_2d(x * 1.7 + 500.0, z * 1.7) + 0.1 * smoothstep(300.0, 600.0, Vector2(x, z).distance_to(CENTRE))


func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 150
	var size := 2700.0
	for row in cells + 1:
		for column in cells + 1:
			var x := (float(column) / cells - 0.5) * size + CENTRE.x
			var z := (float(row) / cells - 0.5) * size
			var shade := smoothstep(-0.03, 0.03, _woods(x, z)) * smoothstep(165.0, 190.0, Vector2(x, z).distance_to(CENTRE))
			st.set_color(Color(shade, 0, 0))
			st.add_vertex(Vector3(x, ground_height(x, z), z))
	for row in cells:
		for column in cells:
			var i := row * (cells + 1) + column
			for index: int in [i, i + 1, i + cells + 2, i, i + cells + 2, i + cells + 1]:
				st.add_index(index)
	st.generate_normals()
	var material := ShaderMaterial.new()
	material.shader = preload("res://terrain.gdshader")
	material.set_shader_parameter("noise", track.noise_texture)
	material.set_shader_parameter("turf_colour", preload("res://assets/sparse_grass/sparse_grass_diffuse_2k.jpg"))
	material.set_shader_parameter("turf_normal", preload("res://assets/sparse_grass/sparse_grass_nor_gl_2k.jpg"))
	material.set_shader_parameter("turf_arm", preload("res://assets/sparse_grass/sparse_grass_arm_2k.jpg"))
	st.set_material(material)
	var node := MeshInstance3D.new()
	node.name = "Terrain"
	node.mesh = st.commit()
	add_child(node)
	node.create_trimesh_collision()


## Fine blades everywhere near the road, with scanned tufts along the verge.
func _build_grass() -> void:
	var clump := _grass_clump()
	var turf := _foliage("res://assets/grass_medium_01/grass_medium_01_diff_1k.jpg", "res://assets/grass_medium_01/grass_medium_01_arm_1k.jpg")
	turf.set_shader_parameter("sway", 0.12)
	turf.set_shader_parameter("upright", 0.7)
	turf.set_shader_parameter("fade_from", 34.0)
	var patches: Array[ArrayMesh] = [preload("res://assets/grass_medium_01/grass_patch_a.res"), preload("res://assets/grass_medium_01/grass_patch_b.res")]
	for patch in patches:
		patch.surface_set_material(0, turf)
	var chunks := int(track.length / 12.0)
	for chunk in chunks:
		for side: float in [-1.0, 1.0]:
			_plant(clump, chunk, chunks, side, GRASS_PER_METRE * 6, Vector2(7.42, GRASS_REACH), 1.6, Vector2(0.8, 1.5), 80.0)
			for patch in patches:
				_plant(patch, chunk, chunks, side, 34, Vector2(7.75, 15.0), 1.3, Vector2(0.75, 1.35), 50.0)


func _plant(mesh: Mesh, chunk: int, chunks: int, side: float, amount: int, reach: Vector2, crowd: float, grow: Vector2, seen_to: float) -> void:
	var middle: Transform3D = track.pose_at((chunk + 0.5) * track.length / chunks)
	var origin := middle * Vector3(side * 12.0, 0, 0)
	var buffer := PackedFloat32Array()
	var count := 0
	for i in amount:
		var pose: Transform3D = track.pose_at((chunk + random.randf()) * track.length / chunks)
		var spot := pose * Vector3(side * lerpf(reach.x, reach.y, pow(random.randf(), crowd)), 0, 0)
		if track.distance_from_centre(spot) < reach.x:
			continue
		var turn := random.randf() * TAU
		var size := random.randf_range(grow.x, grow.y)
		var c := cos(turn) * size
		var s := sin(turn) * size
		buffer.append_array([c, 0, s, spot.x - origin.x, 0, size, 0, 0, -s, 0, c, spot.z - origin.z])
		count += 1
	if count == 0:
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	many.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.position = origin
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = seen_to
	add_child(node)


## A few curved blades; this is repeated many times to make the field.
func _grass_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 11:
		var angle := random.randf() * TAU
		var root := Vector3(random.randf_range(-0.22, 0.22), 0, random.randf_range(-0.22, 0.22))
		var side := Vector3(cos(angle), 0, sin(angle)) * random.randf_range(0.004, 0.008)
		var lean := Vector3(-sin(angle), 0, cos(angle)) * random.randf_range(0.03, 0.14)
		var tall := random.randf_range(0.12, 0.3)
		var middle := root + lean * 0.3 + Vector3.UP * tall * 0.55
		var tip := root + lean + Vector3.UP * tall
		var points := [
			[root - side, 0.0], [root + side, 0.0], [middle + side * 0.7, 0.55],
			[root - side, 0.0], [middle + side * 0.7, 0.55], [middle - side * 0.7, 0.55],
			[middle - side * 0.7, 0.55], [middle + side * 0.7, 0.55], [tip, 1.0]]
		for point: Array in points:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0, point[1]))
			st.add_vertex(point[0])
	var material := ShaderMaterial.new()
	material.shader = preload("res://grass.gdshader")
	material.set_shader_parameter("noise", track.noise_texture)
	st.set_material(material)
	return st.commit()


func _foliage(colour: String, arm: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://foliage.gdshader")
	material.set_shader_parameter("colour", load(colour))
	material.set_shader_parameter("arm", load(arm))
	return material


## Material from a scanned colour, normal and occlusion/roughness set.
func _scanned(prefix: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(prefix + "_diff_1k.jpg")
	material.normal_enabled = true
	material.normal_texture = load(prefix + "_nor_gl_1k.jpg")
	var arm: Texture2D = load(prefix + "_arm_1k.jpg")
	material.ao_enabled = true
	material.ao_texture = arm
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness_texture = arm
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	return material


func _build_trees() -> void:
	var near: ArrayMesh = preload("res://assets/island_tree_02/tree_near.res")
	var mid: ArrayMesh = preload("res://assets/island_tree_02/tree_mid.res")
	var folder := "res://assets/island_tree_02/island_tree_02"
	var leaves := _foliage(folder + "_leaves_diff_1k.jpg", folder + "_leaves_arm_1k.jpg")
	leaves.set_shader_parameter("shaded_inside", true)
	leaves.set_shader_parameter("sway", 0.008)
	leaves.set_shader_parameter("flutter", 0.004)
	leaves.set_shader_parameter("see_through", 0.7)
	for mesh in [near, mid]:
		mesh.surface_set_material(0, _scanned(folder))
		mesh.surface_set_material(1, _scanned(folder + "_branches"))
		mesh.surface_set_material(2, leaves)

	var trunks := StaticBody3D.new()
	add_child(trunks)
	var spots: Array[Transform3D] = []
	while spots.size() < 230:
		var spot := Vector3(random.randf_range(-130, 185), 0, random.randf_range(-145, 150))
		var from_road: float = track.distance_from_centre(spot)
		if from_road < 19.0 or (spot.x < -68 and absf(spot.z) < 34):
			continue
		# Copses with clearings between them, rather than an even scatter.
		if hills.get_noise_2d(spot.x * 9.0, spot.z * 9.0 + 300.0) < -0.08:
			continue
		var pose := _tree_pose(spot)
		spots.append(pose)
		_tree_level(near, pose, 0.0, NEAR_TREES)
		_tree_level(mid, pose, NEAR_TREES, FAR_TREES)
		var shape := CylinderShape3D.new()
		shape.radius = 0.6
		shape.height = 4.0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = spot + Vector3.UP * 2.0
		trunks.add_child(collider)
	_scatter(_far_tree(FAR_TREES), spots, false)

	# Woods on the slopes. Split by direction so those behind the camera are skipped.
	var distant := _far_tree(0.0)
	for sector in 12:
		var woods: Array[Transform3D] = []
		while woods.size() < 1500:
			var angle := (sector + random.randf()) * TAU / 12.0
			var away := lerpf(178.0, 800.0, pow(random.randf(), 0.75))
			var x := CENTRE.x + cos(angle) * away
			var z := sin(angle) * away
			if _woods(x, z) > 0.0:
				woods.append(_tree_pose(Vector3(x, ground_height(x, z) - 0.3, z)))
		_scatter(distant, woods, false)


func _tree_level(mesh: Mesh, pose: Transform3D, from: float, to: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = pose
	node.visibility_range_begin = from
	node.visibility_range_end = to
	add_child(node)


func _far_tree(hide_within: float) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://tree_far.gdshader")
	material.set_shader_parameter("colour", preload("res://assets/island_tree_02/tree_far_colour.png"))
	material.set_shader_parameter("directions", preload("res://assets/island_tree_02/tree_far_directions.png"))
	material.set_shader_parameter("hide_within", hide_within)
	var quad := QuadMesh.new()
	quad.size = Vector2(6.4, 3.6)
	quad.center_offset = Vector3(0, 1.8, 0)
	quad.material = material
	return quad


func _tree_pose(spot: Vector3) -> Transform3D:
	var grow := random.randf_range(2.0, 3.1)
	return Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * grow), spot + Vector3.DOWN * 0.12 * grow)


func _build_bushes() -> void:
	var mesh: ArrayMesh = preload("res://assets/shrub_04/shrub_04.res")
	var material := _scanned("res://assets/shrub_04/shrub_04")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.backlight_enabled = true
	material.metallic_specular = 0.15
	material.albedo_color = Color(0.72, 0.85, 0.6)
	material.backlight = Color(0.12, 0.16, 0.06)
	mesh.surface_set_material(0, material)
	for i in 130:
		var side := -1.0 if i % 3 else 1.0
		var pose: Transform3D = track.pose_at(random.randf() * track.length)
		var spot := pose * Vector3(side * random.randf_range(13.2, 19.0), 0, 0)
		if track.distance_from_centre(spot) < 13.0 or (spot.x < -68 and absf(spot.z) < 34):
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.transform = Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(3.0, 5.5)), spot)
		node.visibility_range_end = 75.0
		add_child(node)


func _scatter(mesh: Mesh, spots: Array[Transform3D], shadows := true) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _material(colour: Color, metallic := 0.0, roughness := 0.7) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = metallic
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## 1 on the outside of a corner, where cars are likely to run wide, and 0 on the straights.
func _corner(offset: float) -> float:
	var before: Transform3D = track.pose_at(offset - 10.0)
	var after: Transform3D = track.pose_at(offset + 10.0)
	return smoothstep(0.2, 0.42, before.basis.z.signed_angle_to(after.basis.z, Vector3.UP))


## Steel crash barrier all the way round the outside, with tyre walls in the corners.
func _build_rail() -> void:
	var profile: Array[Vector2] = [
		Vector2(0, 0.42), Vector2(0.07, 0.47), Vector2(0.07, 0.54), Vector2(0, 0.59),
		Vector2(0, 0.63), Vector2(0.07, 0.68), Vector2(0.07, 0.75), Vector2(0, 0.8)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := PackedVector3Array()
	var posts: Array[Transform3D] = []
	var pieces := int(track.length / 2.0)
	for i in pieces:
		var a: Transform3D = track.pose_at(track.length * i / pieces)
		var b: Transform3D = track.pose_at(track.length * ((i + 1) % pieces) / pieces)
		for j in profile.size() - 1:
			var p := profile[j]
			var q := profile[j + 1]
			var corners := [
				a * Vector3(RAIL_OFFSET + p.x, p.y, 0), a * Vector3(RAIL_OFFSET + q.x, q.y, 0),
				b * Vector3(RAIL_OFFSET + q.x, q.y, 0), b * Vector3(RAIL_OFFSET + p.x, p.y, 0)]
			for index: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(corners[index])
		# The solid wall comes forward to the face of the tyres where there are any.
		var low_a := a * Vector3(lerpf(RAIL_OFFSET, TYRE_FACE, _corner(track.length * i / pieces)), 0, 0)
		var low_b := b * Vector3(lerpf(RAIL_OFFSET, TYRE_FACE, _corner(track.length * ((i + 1) % pieces) / pieces)), 0, 0)
		var up := Vector3.UP * 1.4
		wall.append_array([low_a, low_b, low_b + up, low_a, low_b + up, low_a + up])
		if i % 2 == 0:
			posts.append(a.translated_local(Vector3(RAIL_OFFSET - 0.08, 0.4, 0)))
	st.generate_normals()
	st.set_material(_material(Color(0.5, 0.51, 0.52), 0.85, 0.46))
	var rail := MeshInstance3D.new()
	rail.mesh = st.commit()
	add_child(rail)
	var post := BoxMesh.new()
	post.size = Vector3(0.1, 0.8, 0.12)
	post.material = _material(Color(0.33, 0.34, 0.35), 0.7, 0.55)
	_scatter(post, posts)

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(wall)
	var body := StaticBody3D.new()
	var slippery := PhysicsMaterial.new()
	slippery.friction = 0.1
	body.physics_material_override = slippery
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)


func _build_tyre_walls() -> void:
	var tyre: ArrayMesh = preload("res://assets/old_tyre/old_tyre.res")
	tyre.surface_set_material(0, _scanned("res://assets/old_tyre/old_tyre"))
	var stacks := int(track.length / 0.68)
	var group: Array[Transform3D] = []
	for i in stacks + 1:
		if group.size() > 220 or (i == stacks and not group.is_empty()):
			_scatter(tyre, group)
			group = []
		var offset: float = track.length * i / stacks
		if i == stacks or _corner(offset) < 0.97:
			continue
		var pose: Transform3D = track.pose_at(offset)
		for level in 5:
			var turn := Basis(Vector3.UP, random.randf() * TAU) * Basis(Vector3.RIGHT, PI / 2.0)
			var at := pose * Vector3(TYRE_FACE - 0.36 + random.randf_range(-0.02, 0.02), 0.09 + 0.18 * level, random.randf_range(-0.02, 0.02))
			group.append(Transform3D(turn.scaled(Vector3.ONE * 1.12), at))


## Concrete blocks between the start straight and the infield.
func _build_pit_wall() -> void:
	var block: ArrayMesh = preload("res://assets/concrete_road_barrier/concrete_road_barrier.res")
	block.surface_set_material(0, _scanned("res://assets/concrete_road_barrier/concrete_road_barrier"))
	var body := StaticBody3D.new()
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.55, 0.83, 0.55)
	var spots: Array[Transform3D] = []
	for i in 36:
		var pose: Transform3D = track.pose_at(-30.0 + 1.6 * i)
		var spot := pose.translated_local(Vector3(10.8, 0, 0)).rotated_local(Vector3.UP, PI / 2.0 + PI * (i % 2) + random.randf_range(-0.02, 0.02))
		spots.append(spot)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.transform = spot.translated_local(Vector3(0, 0.41, 0))
		body.add_child(collider)
	_scatter(block, spots)


## Snapshots of the surroundings, taken once, that the car's paint and glass reflect.
func _build_reflections() -> void:
	for i in 10:
		var probe := ReflectionProbe.new()
		probe.position = (track.pose_at(track.length * i / 10.0) as Transform3D).origin + Vector3.UP * 2.2
		probe.size = Vector3(80, 40, 80)
		probe.blend_distance = 12.0
		probe.max_distance = 300.0
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.cull_mask = 1  # the car is on layer 2, so it doesn't reflect itself
		add_child(probe)


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)


func _text(parent: Node3D, words: String, at: Vector3, colour: Color, turn := 180.0) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 110
	label.pixel_size = 0.008
	label.outline_size = 0
	label.modulate = colour
	label.shaded = true
	label.position = at
	label.rotation_degrees.y = turn
	parent.add_child(label)


func _build_gantry() -> void:
	var gantry := Node3D.new()
	gantry.transform = track.pose_at(0.9)
	add_child(gantry)
	var steel := _material(Color(0.08, 0.085, 0.1), 0.6, 0.4)
	var white := _material(Color(0.85, 0.85, 0.85))
	for side: float in [-1.0, 1.0]:
		for corner: float in [-0.3, 0.3]:
			_box(gantry, Vector3(0.12, 6.4, 0.12), Vector3(8.6 * side + corner, 3.2, corner), steel)
			_box(gantry, Vector3(0.12, 6.4, 0.12), Vector3(8.6 * side + corner, 3.2, -corner), steel)
		for step in 8:
			_box(gantry, Vector3(0.7, 0.06, 0.7), Vector3(8.6 * side, 0.4 + 0.8 * step, 0), steel)
	_box(gantry, Vector3(18.0, 1.5, 0.5), Vector3(0, 6.1, 0), _material(Color(0.02, 0.025, 0.035), 0.1, 0.35))
	for i in 30:
		_box(gantry, Vector3(0.6, 0.15, 0.52), Vector3(-8.7 + 0.6 * i, 5.42 + 0.15 * (i % 2), 0), white)
	_text(gantry, "START  /  FINISH", Vector3(0, 6.25, -0.27), Color(1, 1, 1))
	_text(gantry, "LAP RACER", Vector3(0, 6.25, 0.27), Color(1, 0.75, 0.2), 0.0)


## Advertising boards for made-up brands.
func _build_boards() -> void:
	var names := ["APEX OIL", "VOLTA", "NORDLYS", "KITE TYRES", "REDLINE", "HALCYON"]
	var colours := [
		Color(0.05, 0.12, 0.35), Color(0.75, 0.45, 0.02), Color(0.02, 0.28, 0.25),
		Color(0.5, 0.03, 0.03), Color(0.03, 0.03, 0.035), Color(0.25, 0.1, 0.35)]
	for i in 20:
		var pose: Transform3D = track.pose_at(track.length * (i + 0.3) / 20.0)
		var board := Node3D.new()
		# Turned so that local -Z points at the road.
		board.transform = pose.translated_local(Vector3(RAIL_OFFSET - 1.1, 0, 0)).rotated_local(Vector3.UP, -PI / 2.0)
		add_child(board)
		var which := i % names.size()
		_box(board, Vector3(6.0, 1.15, 0.08), Vector3(0, 1.0, 0), _material(colours[which], 0.0, 0.4))
		_text(board, names[which], Vector3(0, 1.03, -0.05), Color(0.95, 0.95, 0.95))


func _build_grandstand() -> void:
	var stand := Node3D.new()
	stand.transform = track.pose_at(4.0).translated_local(Vector3(-17.0, 0, 0))
	add_child(stand)
	var concrete := _material(Color(0.36, 0.35, 0.33), 0.0, 0.9)
	concrete.normal_enabled = true
	concrete.normal_texture = preload("res://assets/asphalt_track/asphalt_track_nor_gl_2k.jpg")
	concrete.uv1_triplanar = true
	concrete.uv1_scale = Vector3.ONE * 0.4
	var steel := _material(Color(0.75, 0.76, 0.78), 0.6, 0.35)
	var seats: Array[Transform3D] = []
	for row in 9:
		_box(stand, Vector3(0.95, 0.6 + 0.5 * row, 44), Vector3(-0.95 * row, (0.6 + 0.5 * row) / 2.0, 0), concrete)
		for seat in 62:
			if seat % 21 != 20:
				seats.append(stand.transform * Transform3D(Basis(), Vector3(-0.95 * row, 0.6 + 0.5 * row, -21.4 + seat * 0.7)))
	for post in 7:
		_box(stand, Vector3(0.2, 9.0, 0.2), Vector3(-8.6, 4.5, -21 + 7 * post), steel)
	var roof := Node3D.new()
	roof.position = Vector3(-4.2, 8.7, 0)
	roof.rotation_degrees.z = 7
	stand.add_child(roof)
	_box(roof, Vector3(10.5, 0.16, 45), Vector3.ZERO, steel)
	_scatter(_seat_mesh(), seats)


## A folding stadium seat: base, back and stem.
func _seat_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [
			[Vector3(0.42, 0.05, 0.46), Vector3(0.0, 0.42, 0), 0.0], [Vector3(0.05, 0.42, 0.46), Vector3(-0.22, 0.64, 0), 0.18],
			[Vector3(0.06, 0.42, 0.3), Vector3(-0.1, 0.21, 0), 0.0]]:
		var box := BoxMesh.new()
		box.size = part[0]
		st.append_from(box, 0, Transform3D(Basis(Vector3.BACK, part[2]), part[1]))
	st.set_material(_material(Color(0.025, 0.07, 0.19), 0.0, 0.45))
	return st.commit()
