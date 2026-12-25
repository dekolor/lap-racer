extends Node3D

const RAIL_OFFSET := -11.0
const TYRE_FACE := -10.15
const NEAR_TREES := 42.0
const FAR_TREES := 125.0
const GRASS_REACH := 27.0
const GRASS_PER_METRE := 140
const CENTRE := Vector2(28, 0)
const ISLAND := 0
const FIRST_FIR := 1
const SMALL := 4
const JACARANDA := 5
const FIR_TINT := Vector3(1.0, 1.0, 1.0)
const SMALL_TINT := Vector3(1.0, 1.0, 1.0)
const BIG_TINT := Vector3(1.0, 1.0, 1.0)
const BrowserLook := preload("res://browser_look.gd")
const Buildings := preload("res://buildings.gd")
const Trackside := preload("res://trackside.gd")

var hills := FastNoiseLite.new()
var random := RandomNumberGenerator.new()
var buildings := Buildings.new()
var trackside := Trackside.new()

@onready var track: Node3D = get_parent().get_node("Track")


func _ready() -> void:
	random.seed = 7
	hills.seed = 3
	hills.frequency = 0.0032
	hills.fractal_octaves = 5
	add_child(trackside)
	trackside.build(track)
	add_child(buildings)
	buildings.build(track)
	_build_terrain()
	_build_grass()
	_build_trees()
	_build_bushes()
	_build_rail()
	_build_tyre_walls()
	_build_pit_wall()
	if not BrowserLook.light():
		_build_reflections()


func ground_height(x: float, z: float) -> float:
	var away := Vector2(x, z).distance_to(CENTRE)
	var rise := smoothstep(175.0, 620.0, away)
	return rise * (38.0 + 95.0 * (hills.get_noise_2d(x, z) + 0.25)) + smoothstep(500.0, 1150.0, away) * 70.0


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
	var keep := 3 if BrowserLook.light() else 1
	var buffer := PackedFloat32Array()
	var count := 0
	for i in amount:
		var offset: float = (chunk + random.randf()) * track.length / chunks
		var aside := side * lerpf(reach.x, reach.y, pow(random.randf(), crowd))
		var spot: Vector3 = track.pose_at(offset) * Vector3(aside, 0, 0)
		if trackside.covered(offset, aside) or _indoors(spot) or track.distance_from_centre(spot) < reach.x:
			continue
		var turn := random.randf() * TAU
		var size := random.randf_range(grow.x, grow.y)
		if i % keep:
			continue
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
	node.visibility_range_end = seen_to * (0.6 if BrowserLook.light() else 1.0)
	add_child(node)


func _indoors(spot: Vector3) -> bool:
	return (spot.x > -40.0 and spot.x < -28.0 and spot.z > -26.0 and spot.z < 33.0) or (spot.x < -76.0 and spot.x > -92.0 and absf(spot.z - 4.0) < 25.0)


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


func _tree_kinds() -> Array[Dictionary]:
	var kinds: Array[Dictionary] = []
	var folder := "res://assets/island_tree_02/island_tree_02"
	var leaves := _foliage(folder + "_leaves_diff_1k.jpg", folder + "_leaves_arm_1k.jpg")
	leaves.set_shader_parameter("shaded_inside", true)
	leaves.set_shader_parameter("sway", 0.008)
	leaves.set_shader_parameter("flutter", 0.004)
	leaves.set_shader_parameter("see_through", 0.7)
	kinds.append({"folder": "res://assets/island_tree_02/", "mesh": "tree", "far": "tree_far", "row": -1.0, "size": Vector2(6.4, 3.6),
		"grow": Vector2(2.0, 3.1), "trunk": 0.6, "tallness": Vector2(1.05, 1.75), "tint": Vector3.ONE,
		"skins": [_scanned(folder), _scanned(folder + "_branches"), leaves]})
	folder = "res://assets/fir_sapling_medium/"
	var needles := _leaf_cards(folder, FIR_TINT)
	for i in 3:
		kinds.append({"folder": folder, "mesh": "fir_" + "abc"[i], "far": "far", "row": float(i), "size": Vector2(6.0, 9.1875),
			"grow": Vector2(1.2, 1.9), "trunk": 0.3, "tallness": Vector2(0.95, 1.15), "tint": FIR_TINT,
			"skins": [_scanned(folder + "fir_sapling_medium_branches"), needles]})
	folder = "res://assets/tree_small_02/"
	kinds.append({"folder": folder, "mesh": "small", "far": "far", "row": -1.0, "size": Vector2(6.4, 4.8),
		"grow": Vector2(1.7, 2.5), "trunk": 0.35, "tallness": Vector2(0.95, 1.2), "tint": SMALL_TINT,
		"skins": [_scanned(folder + "tree_small_02"), _scanned(folder + "tree_small_02_branch"), _leaf_cards(folder, SMALL_TINT)]})
	folder = "res://assets/jacaranda_tree/"
	kinds.append({"folder": folder, "mesh": "jacaranda", "far": "far", "row": -1.0, "size": Vector2(26.0, 20.0),
		"grow": Vector2(0.65, 0.95), "trunk": 0.6, "tallness": Vector2(0.9, 1.1), "tint": BIG_TINT,
		"skins": [_scanned(folder + "jacaranda_tree_trunk"), _scanned(folder + "jacaranda_tree_branches"), _leaf_cards(folder, BIG_TINT)]})
	return kinds


func _leaf_cards(folder: String, tint: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://leaf_cards.gdshader")
	material.set_shader_parameter("colour", load(folder + "leaves.png"))
	material.set_shader_parameter("tint", tint)
	return material


func _tree_kind(x: float, z: float, height: float) -> int:
	var firs := hills.get_noise_2d(x * 4.0 - 700.0, z * 4.0) + 0.3 * smoothstep(10.0, 90.0, height) + random.randf_range(-0.1, 0.1)
	if firs > 0.03:
		return FIRST_FIR + random.randi() % 3
	var other := random.randf()
	if other < 0.42:
		return ISLAND
	return SMALL if other < 0.85 else JACARANDA


func _room_for(kind: int, spot: Vector3) -> bool:
	if buildings.in_the_way(spot):
		return false
	if kind != JACARANDA:
		return track.distance_from_centre(spot) > 19.0
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if buildings.in_the_way(spot + side * 9.0):
			return false
	return track.distance_from_centre(spot) > 25.0


func _build_trees() -> void:
	var kinds := _tree_kinds()
	var spots: Array[Array] = []
	for kind in kinds:
		spots.append([] as Array[Transform3D])
		for level: String in ["_near", "_mid"]:
			var mesh: ArrayMesh = load(kind.folder + kind.mesh + level + ".res")
			for i in mesh.get_surface_count():
				mesh.surface_set_material(i, kind.skins[i])
			kind[level] = mesh

	var near := NEAR_TREES * (0.45 if BrowserLook.light() else 1.0)
	var trunks := StaticBody3D.new()
	add_child(trunks)
	var planted := 0
	while planted < 230:
		var spot := Vector3(random.randf_range(-130, 185), 0, random.randf_range(-145, 150))
		if hills.get_noise_2d(spot.x * 9.0, spot.z * 9.0 + 300.0) < -0.08:
			continue
		var pick := _tree_kind(spot.x, spot.z, 0.0)
		if not _room_for(pick, spot):
			continue
		var kind := kinds[pick]
		var pose := _tree_pose(spot, kind.grow)
		spots[pick].append(pose)
		planted += 1
		_tree_level(kind._near, pose, 0.0, near)
		_tree_level(kind._mid, pose, near, FAR_TREES)
		var shape := CylinderShape3D.new()
		shape.radius = kind.trunk
		shape.height = 4.0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = spot + Vector3.UP * 2.0
		trunks.add_child(collider)
	for i in kinds.size():
		if not spots[i].is_empty():
			_scatter(_far_tree(kinds[i], FAR_TREES), spots[i], false)

	var distant: Array[QuadMesh] = []
	for kind in kinds:
		distant.append(_far_tree(kind, 0.0))
	for sector in 12:
		var woods: Array[Array] = []
		for kind in kinds:
			woods.append([] as Array[Transform3D])
		var grown := 0
		while grown < 1500:
			var angle := (sector + random.randf()) * TAU / 12.0
			var away := lerpf(178.0, 800.0, pow(random.randf(), 0.75))
			var x := CENTRE.x + cos(angle) * away
			var z := sin(angle) * away
			if _woods(x, z) > 0.0:
				var height := ground_height(x, z)
				var pick := _tree_kind(x, z, height)
				if pick > FIRST_FIR and pick < SMALL:
					pick = FIRST_FIR
				woods[pick].append(_tree_pose(Vector3(x, height - 0.3, z), kinds[pick].grow * 1.1))
				grown += 1
		for i in kinds.size():
			if not woods[i].is_empty():
				_scatter(distant[i], woods[i], false)


func _tree_level(mesh: Mesh, pose: Transform3D, from: float, to: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = pose
	node.visibility_range_begin = from
	node.visibility_range_end = to
	add_child(node)


func _far_tree(kind: Dictionary, hide_within: float) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://tree_far.gdshader")
	material.set_shader_parameter("colour", load(kind.folder + kind.far + "_colour.png"))
	material.set_shader_parameter("directions", load(kind.folder + kind.far + "_directions.png"))
	material.set_shader_parameter("hide_within", hide_within)
	material.set_shader_parameter("tint", kind.tint)
	if hide_within > 0.0:
		material.set_shader_parameter("only_row", kind.row)
	else:
		material.set_shader_parameter("tallness", kind.tallness)
	var quad := QuadMesh.new()
	quad.size = kind.size
	quad.center_offset = Vector3(0, kind.size.y / 2.0, 0)
	quad.material = material
	return quad


func _tree_pose(spot: Vector3, range_of_size: Vector2) -> Transform3D:
	var grow := random.randf_range(range_of_size.x, range_of_size.y)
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
		if track.distance_from_centre(spot) < 14.5 or buildings.in_the_way(spot) or trackside.covered(track.progress_of(spot), track.distance_from_centre(spot)):
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.transform = Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(3.0, 5.5)), spot)
		node.visibility_range_end = 75.0
		add_child(node)


func _scatter(mesh: Mesh, spots: Array[Transform3D], shadows := true) -> MultiMeshInstance3D:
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
	return node


func _material(colour: Color, metallic := 0.0, roughness := 0.7) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = metallic
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _corner(offset: float) -> float:
	var before: Transform3D = track.pose_at(offset - 10.0)
	var after: Transform3D = track.pose_at(offset + 10.0)
	return smoothstep(0.2, 0.42, before.basis.z.signed_angle_to(after.basis.z, Vector3.UP))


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
	var group: Array[Transform3D] = []
	var last := Vector3.INF
	for i in int(track.length / 0.05):
		var offset := i * 0.05
		if group.size() >= 90:
			_tyre_group(tyre, group)
			group = []
		if minf(_corner(offset - 2.0), _corner(offset + 2.0)) < 0.9:
			continue
		var pose: Transform3D = track.pose_at(offset)
		var foot := pose * Vector3(TYRE_FACE - 0.36, 0, 0)
		if foot.distance_to(last) < 0.76:
			continue
		last = foot
		for level in 5:
			var turn := Basis(Vector3.UP, random.randf() * TAU) * Basis(Vector3.RIGHT, PI / 2.0)
			var at := pose * Vector3(TYRE_FACE - 0.36 + random.randf_range(-0.02, 0.02), 0.09 + 0.18 * level, random.randf_range(-0.02, 0.02))
			group.append(Transform3D(turn.scaled(Vector3.ONE * 1.12), at))
	if not group.is_empty():
		_tyre_group(tyre, group)


func _tyre_group(tyre: Mesh, spots: Array[Transform3D]) -> void:
	var nearby := _scatter(tyre, spots, false)
	nearby.visibility_range_end = 40.0
	var plain := TorusMesh.new()
	plain.inner_radius = 0.17
	plain.outer_radius = 0.345
	plain.rings = 12
	plain.ring_segments = 6
	plain.material = _material(Color(0.035, 0.034, 0.033), 0.0, 0.9)
	var flat: Array[Transform3D] = []
	for spot in spots:
		flat.append(spot * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
	var shadow := _scatter(plain, flat)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.visibility_range_end = 40.0
	var far := _scatter(plain, flat, false)
	far.visibility_range_begin = 40.0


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


func _build_reflections() -> void:
	for i in 10:
		var probe := ReflectionProbe.new()
		probe.position = (track.pose_at(track.length * i / 10.0) as Transform3D).origin + Vector3.UP * 2.2
		probe.size = Vector3(80, 40, 80)
		probe.blend_distance = 12.0
		probe.max_distance = 300.0
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.cull_mask = 1
		add_child(probe)
