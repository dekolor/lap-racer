extends Node3D

const BrowserLook := preload("res://browser_look.gd")
const Kit := preload("res://kit.gd")
const GARAGE_FLOOR := Rect2(-39.3, -25, 10, 48)
const BAY := 6.0
const ROWS := 12
const RISE := 0.42
const RUN := 0.85
const FIRST := Vector2(1.9, 1.5)
const AISLES: Array[float] = [-18.0, -6.0, 6.0, 18.0]
const TUNNELS: Array[float] = [-12.0, 12.0]

var track: Node3D
var concrete: ShaderMaterial
var steel: ShaderMaterial
var dark: ShaderMaterial
var white: ShaderMaterial
var blue: ShaderMaterial
var red: ShaderMaterial
var sheet: ShaderMaterial
var rail: ShaderMaterial
var black := StandardMaterial3D.new()
var glass := StandardMaterial3D.new()
var lamp := StandardMaterial3D.new()
var signs: StandardMaterial3D
var boards: StandardMaterial3D
var solids := StaticBody3D.new()


func build(on_track: Node3D) -> void:
	track = on_track
	var noise: Texture2D = track.noise_texture
	concrete = Kit.paint(noise, Color(0.62, 0.6, 0.56), 0.88, 0.0, 0.0, 0.5)
	steel = Kit.paint(noise, Color(0.72, 0.74, 0.76), 0.45, 0.35, 0.0, 0.25)
	dark = Kit.paint(noise, Color(0.13, 0.14, 0.16), 0.5, 0.2)
	white = Kit.paint(noise, Color(0.86, 0.87, 0.87), 0.5, 0.0, 0.0, 0.22)
	blue = Kit.paint(noise, Color(0.07, 0.2, 0.48), 0.45, 0.0, 0.0, 0.2)
	red = Kit.paint(noise, Color(0.72, 0.07, 0.07), 0.45, 0.0, 0.0, 0.2)
	sheet = Kit.paint(noise, Color(0.78, 0.8, 0.82), 0.5, 0.25, 4.0, 0.25)
	rail = Kit.paint(noise, Color(0.8, 0.81, 0.82), 0.35, 0.6, 0.0, 0.1)
	black.albedo_color = Color(0.012, 0.012, 0.014)
	black.roughness = 0.9
	glass.albedo_color = Color(0.03, 0.045, 0.055)
	glass.metallic = 0.55
	glass.roughness = 0.06
	lamp.albedo_color = Color(0.9, 0.92, 0.95)
	lamp.emission_enabled = true
	lamp.emission = Color(0.9, 0.95, 1.0)
	lamp.emission_energy_multiplier = 2.5
	signs = Kit.printed(Kit.SIGNS)
	boards = Kit.printed(preload("res://assets/signs/boards.png"))
	var slippery := PhysicsMaterial.new()
	slippery.friction = 0.1
	solids.physics_material_override = slippery
	add_child(solids)
	_grandstand(Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(-76.5, 0, 4)))
	_pit_building(Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(-39.3, 0, -1)))
	_gantry(track.pose_at(0.9))
	_footbridge(track.pose_at(398.0))


func in_the_way(spot: Vector3) -> bool:
	if spot.x < -68.0 and spot.x > -96.0 and absf(spot.z - 4.0) < 34.0:
		return true
	if spot.x > -62.0 and spot.x < -20.0 and absf(spot.z) < 44.0:
		return true
	return spot.distance_to(track.pose_at(398.0).origin) < 24.0


func _solid(at: Transform3D, size: Vector3, middle: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = at.translated_local(middle)
	solids.add_child(collider)


static func brand(which: int) -> Rect2:
	which = posmod(which, 16)
	return Rect2(1536 * (which % 2), 240 * (which / 2), 1536, 240)


func _grandstand(at: Transform3D) -> void:
	var kit := Kit.new()
	kit.place = at
	var top := FIRST + Vector2(RUN, RISE) * ROWS
	kit.box(concrete, Vector3(48, 1.5, 0.25), Vector3(0, 0.75, 0.2))
	kit.box(blue, Vector3(48, 0.35, 0.02), Vector3(0, 1.2, 0.06))
	kit.box(concrete, Vector3(48, 0.2, 1.8), Vector3(0, 1.4, 1.1))
	kit.railing(rail, Vector3(-24, 1.5, 0.2), Vector3(24, 1.5, 0.2))
	for row in ROWS:
		var back := FIRST.x + RUN * row
		var high := FIRST.y + RISE * row
		for piece: Vector2 in _row_pieces(row):
			var middle := (piece.x + piece.y) / 2.0
			kit.box(concrete, Vector3(piece.y - piece.x, 0.12, RUN + 0.1), Vector3(middle, high - 0.06, back + RUN / 2.0))
			kit.box(concrete, Vector3(piece.y - piece.x, RISE, 0.12), Vector3(middle, high - RISE / 2.0, back + 0.06))
		for aisle in AISLES:
			kit.box(concrete, Vector3(1.2, RISE / 2.0, 0.42), Vector3(aisle, high - RISE * 0.75, back - 0.21))
			kit.box(_yellow(), Vector3(1.2, 0.012, 0.05), Vector3(aisle, high - RISE / 2.0, back - 0.39))
			kit.box(_yellow(), Vector3(1.2, 0.012, 0.05), Vector3(aisle, high + 0.003, back + 0.03))
			if row % 2 == 0 and row > 0:
				var foot := Vector3(aisle, high, back + 0.5)
				kit.tube(rail, foot, foot + Vector3.UP * 0.95, 0.024)
				kit.tube(rail, foot + Vector3(0, 0.95, 0), foot + Vector3(0, 0.95 + RISE, RUN), 0.024)
				kit.tube(rail, foot + Vector3(0, RISE, RUN), foot + Vector3(0, 0.95 + RISE, RUN), 0.024)
	for tunnel in TUNNELS:
		var low := FIRST + Vector2(RUN, RISE) * 2.0
		var deep := RUN * 4.0
		kit.box(concrete, Vector3(2.4, 0.15, deep), Vector3(tunnel, low.y - 0.07, low.x + deep / 2.0))
		kit.box(black, Vector3(2.4, 1.9, 0.05), Vector3(tunnel, low.y + 0.75, low.x + deep))
		for side: float in [-1.25, 1.25]:
			kit.box(concrete, Vector3(0.16, 2.5, deep), Vector3(tunnel + side, low.y + 0.8, low.x + deep / 2.0))
			kit.railing(rail, Vector3(tunnel + side, low.y + 1.85, low.x), Vector3(tunnel + side, low.y + 1.85, low.x + deep), 0.6, 1.1)
		kit.railing(rail, Vector3(tunnel - 1.25, low.y + RISE * 4.0, low.x + deep + 0.05), Vector3(tunnel + 1.25, low.y + RISE * 4.0, low.x + deep + 0.05), 0.95, 1.2)
	kit.box(concrete, Vector3(48, 0.2, 1.8), Vector3(0, top.y - 0.1, top.x + 0.9))
	kit.box(Kit.paint(track.noise_texture, Color(0.1, 0.22, 0.45), 0.5, 0.1, 4.0, 0.25), Vector3(48, 3.2, 0.1), Vector3(0, top.y + 0.3, top.x + 1.85))
	var eaves := Vector2(top.x + 2.3, 11.3)
	var tip := Vector2(-0.3, 12.7)
	for i in 9:
		var x := -24.0 + BAY * i
		kit.beam(concrete, Vector3(x, FIRST.y - 0.55, FIRST.x - 0.4), Vector3(x, top.y - 0.55, top.x + 1.6), 0.35, 0.6)
		for z: float in [5.0, 9.0]:
			var under := FIRST.y - 0.7 + (z - FIRST.x) * RISE / RUN
			kit.box(concrete, Vector3(0.4, under, 0.4), Vector3(x, under / 2.0, z))
		kit.beam(steel, Vector3(x, 0, eaves.x), Vector3(x, 13.6, eaves.x), 0.32)
		kit.box(concrete, Vector3(0.9, 0.4, 0.9), Vector3(x, 0.2, eaves.x))
		_roof_truss(kit, x, eaves, tip)
		kit.tube(steel, Vector3(x, 13.5, eaves.x), Vector3(x, lerpf(eaves.y, tip.y, 0.62), lerpf(eaves.x, tip.x, 0.62)), 0.04)
		kit.tube(steel, Vector3(x, 13.5, eaves.x), Vector3(x, 6.0, eaves.x + 1.6), 0.04)
		if i < 8 and i % 3 != 1:
			for swap in 2:
				kit.tube(steel, Vector3(x + BAY * swap, 0.4, eaves.x), Vector3(x + BAY * (1 - swap), top.y - 0.6, eaves.x), 0.05)
	for i in 9:
		var part := i / 8.0
		kit.beam(steel, Vector3(-24.4, lerpf(eaves.y, tip.y, part) + 0.09, lerpf(eaves.x, tip.x, part)), Vector3(24.4, lerpf(eaves.y, tip.y, part) + 0.09, lerpf(eaves.x, tip.x, part)), 0.1, 0.16)
	kit.beam(sheet, Vector3(0, eaves.y + 0.16, eaves.x + 0.5), Vector3(0, tip.y + 0.22, tip.x - 0.3), 49.2, 0.05)
	kit.box(blue, Vector3(49.2, 0.95, 0.12), Vector3(0, tip.y - 0.1, tip.x - 0.36))
	for i in 3:
		kit.sign_face(signs, Vector3(-16.2 + 16.2 * i, tip.y - 0.1, tip.x - 0.43), Vector2(14.4, 0.9), Rect2(0, 600, 2048, 128))
	for i in 16:
		var spot := Vector3(-22.5 + 3.0 * i, tip.y - 0.75, tip.x + 0.5)
		kit.box(dark, Vector3(0.55, 0.3, 0.3), spot, Basis(Vector3.RIGHT, 0.5))
		kit.tube(dark, spot, spot + Vector3.UP * 0.6, 0.025, 4)
	kit.box(white, Vector3(10, 2.5, 1.7), Vector3(0, top.y + 1.45, top.x + 0.95))
	kit.box(glass, Vector3(9.6, 1.2, 0.04), Vector3(0, top.y + 1.75, top.x + 0.08))
	for i in 7:
		kit.box(dark, Vector3(0.07, 1.25, 0.07), Vector3(-4.8 + 1.6 * i, top.y + 1.75, top.x + 0.07))
	for end: float in [-1.0, 1.0]:
		kit.railing(rail, Vector3(24 * end, FIRST.y, FIRST.x), Vector3(24 * end, top.y, top.x), 1.1, 0.95)
		kit.railing(rail, Vector3(24 * end, top.y, top.x), Vector3(24 * end, top.y, top.x + 1.8))
		for step in 8:
			var high := 1.5 - 0.18 * (step + 1)
			kit.box(concrete, Vector3(0.32, high, 1.7), Vector3((24.15 + 0.3 * step) * end, high / 2.0, 1.1))
		for side: float in [0.25, 1.95]:
			kit.railing(rail, Vector3(24 * end, 1.4, side), Vector3(26.4 * end, 0.0, side), 1.0, 1.2)
	kit.commit(self)
	_seats(at)
	for i in 5:
		_flag(at * Vector3(-24 + 12 * i, 13.6, eaves.x), 3.2, i)


func _row_pieces(row: int) -> Array[Vector2]:
	if row < 2 or row > 5:
		return [Vector2(-24, 24)]
	return [Vector2(-24, TUNNELS[0] - 1.2), Vector2(TUNNELS[0] + 1.2, TUNNELS[1] - 1.2), Vector2(TUNNELS[1] + 1.2, 24)]


var _yellow_paint: ShaderMaterial
func _yellow() -> ShaderMaterial:
	if not _yellow_paint:
		_yellow_paint = Kit.paint(track.noise_texture, Color(0.85, 0.62, 0.05), 0.6, 0.0, 0.0, 0.5)
	return _yellow_paint


func _roof_truss(kit: Kit, x: float, eaves: Vector2, tip: Vector2) -> void:
	var low := Vector2(eaves.x, eaves.y - 1.7)
	var last := Vector2(tip.x, tip.y - 0.25)
	kit.beam(steel, Vector3(x, eaves.y, eaves.x), Vector3(x, tip.y, tip.x), 0.16, 0.18)
	kit.beam(steel, Vector3(x, low.y, low.x), Vector3(x, last.y, last.x), 0.14, 0.14)
	for bay in 9:
		var a := bay / 9.0
		var b := (bay + 1) / 9.0
		var upper := eaves.lerp(tip, b)
		var lower := low.lerp(last, b)
		var from := low.lerp(last, a)
		kit.tube(steel, Vector3(x, upper.y, upper.x), Vector3(x, lower.y, lower.x), 0.035, 5)
		kit.tube(steel, Vector3(x, from.y, from.x), Vector3(x, upper.y, upper.x), 0.04, 5)


func _seats(at: Transform3D) -> void:
	var spots: Array[Transform3D] = []
	var colours: Array[Color] = []
	var random := RandomNumberGenerator.new()
	random.seed = 11
	for row in ROWS:
		var x := -23.6
		while x < 23.7:
			x += 0.52
			var blocked := x > 23.7
			for aisle in AISLES:
				blocked = blocked or absf(x - aisle) < 0.88
			for tunnel in TUNNELS:
				blocked = blocked or (row in [2, 3, 4, 5] and absf(x - tunnel) < 1.6)
			if blocked:
				continue
			spots.append(at * Transform3D(Basis(), Vector3(x, FIRST.y + RISE * row, FIRST.x + RUN * row + 0.5)))
			var pale := fposmod(x + row * 0.55, 12.0) < 1.7
			var fade := random.randf_range(0.85, 1.2)
			colours.append((Color(0.62, 0.64, 0.66) if pale else Color(0.035, 0.1, 0.3)) * fade)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _seat_mesh()
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
		many.set_instance_color(i, colours[i].linear_to_srgb() if BrowserLook.active() else colours[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	add_child(node)


func _seat_mesh() -> ArrayMesh:
	var side_on: Array[Vector2] = [
		Vector2(-0.24, 0.41), Vector2(-0.2, 0.445), Vector2(0.08, 0.42), Vector2(0.15, 0.45), Vector2(0.18, 0.52), Vector2(0.23, 0.76), Vector2(0.25, 0.8)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in side_on.size():
		for j in 5:
			var across := j / 2.0 - 1.0
			var lift := 0.035 * across * across
			st.set_uv(Vector2(j, i))
			st.add_vertex(Vector3(across * 0.22, side_on[i].y + (lift if i < 4 else 0.0), side_on[i].x - (lift if i > 3 else 0.0)))
	for i in side_on.size() - 1:
		for j in 4:
			var k := i * 5 + j
			for index: int in [k, k + 5, k + 6, k, k + 6, k + 1]:
				st.add_index(index)
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.42
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	return st.commit()


func _flag(foot: Vector3, tall: float, which: int) -> void:
	var kit := Kit.new()
	kit.tube(rail, foot, foot + Vector3.UP * tall, 0.03)
	kit.commit(self)
	var colours := [Color(0.75, 0.05, 0.06), Color(0.85, 0.85, 0.85), Color(0.05, 0.16, 0.5), Color(0.9, 0.62, 0.02)]
	var material := ShaderMaterial.new()
	material.shader = preload("res://flag.gdshader")
	material.set_shader_parameter("colour", colours[which % 4])
	material.set_shader_parameter("band", colours[(which + 1) % 4])
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(1.7, 1.0)
	cloth.subdivide_width = 14
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.center_offset = Vector3(0.88, 0, 0)
	cloth.material = material
	var node := MeshInstance3D.new()
	node.mesh = cloth
	node.position = foot + Vector3.UP * (tall - 0.55)
	node.rotation.y = 0.9
	add_child(node)


func _pit_building(at: Transform3D) -> void:
	var kit := Kit.new()
	kit.place = at
	var floor_paint := Kit.paint(track.noise_texture, Color(0.5, 0.52, 0.54), 0.3, 0.0, 0.0, 0.3)
	var shutter := Kit.paint(track.noise_texture, Color(0.7, 0.72, 0.74), 0.45, 0.3, 9.0, 0.25)
	shutter.set_shader_parameter("ribs_level", true)
	var team := [red, blue, dark, _yellow(), white, red, blue, dark]
	kit.quad(floor_paint, Vector3(24, 0.036, 0), Vector3(24, 0.036, 10), Vector3(-24, 0.036, 10), Vector3(-24, 0.036, 0))
	kit.box(white, Vector3(48.4, 4.2, 0.3), Vector3(0, 2.1, 10))
	kit.box(white, Vector3(48.4, 1.0, 0.4), Vector3(0, 3.8, 0.2))
	kit.box(concrete, Vector3(49, 0.35, 14), Vector3(0, 4.45, 4.5))
	for i in 9:
		kit.box(white, Vector3(0.4, 4.2, 10), Vector3(-24 + BAY * i, 2.1, 5))
		kit.box(dark, Vector3(0.44, 0.5, 0.3), Vector3(-24 + BAY * i, 0.25, 0.1))
		_solid(at, Vector3(0.44, 4.2, 10), Vector3(-24 + BAY * i, 2.1, 5))
	for i in 8:
		var x := -21.0 + BAY * i
		kit.sign_face(signs, Vector3(x + 2.0, 3.8, -0.02), Vector2(1.3, 0.65), Rect2(256 * (7 - i), 1048, 256, 128))
		kit.sign_face(boards, Vector3(x - 0.7, 3.8, -0.02), Vector2(3.8, 0.6), brand(i * 5 + 2))
		if i in [2, 5]:
			kit.box(shutter, Vector3(5.6, 3.3, 0.08), Vector3(x, 1.65, 0.3))
			_solid(at, Vector3(5.6, 3.3, 0.3), Vector3(x, 1.65, 0.3))
			continue
		_garage(kit, x, team[i])
		_solid(at, Vector3(5.6, 3.3, 2.2), Vector3(x, 1.65, 9.0))
	kit.box(glass, Vector3(48, 3.2, 0.1), Vector3(0, 6.25, 0.1))
	kit.box(white, Vector3(48.4, 3.3, 9.8), Vector3(0, 6.25, 5.1))
	kit.box(dark, Vector3(48.4, 0.25, 0.2), Vector3(0, 4.75, 0.05))
	for i in 33:
		kit.box(dark, Vector3(0.07, 3.2, 0.12), Vector3(-24 + 1.5 * i, 6.25, 0.02))
	kit.box(dark, Vector3(48, 0.07, 0.12), Vector3(0, 7.2, 0.02))
	for i in 25:
		kit.box(rail, Vector3(0.05, 1.1, 0.05), Vector3(-24.2 + 48.4 * i / 24.0, 5.15, -2.35))
	kit.tube(rail, Vector3(-24.3, 5.7, -2.35), Vector3(24.3, 5.7, -2.35), 0.035)
	for i in 4:
		kit.tube(rail, Vector3(-24.3, 4.8 + 0.2 * i, -2.35), Vector3(24.3, 4.8 + 0.2 * i, -2.35), 0.012, 4)
	kit.box(red, Vector3(49.04, 0.12, 0.04), Vector3(0, 4.36, -2.51))
	for i in 9:
		kit.tube(white, Vector3(-24 + BAY * i, 4.6, -2.0), Vector3(-24 + BAY * i, 8.0, -2.0), 0.09, 8)
	kit.box(white, Vector3(50, 0.4, 14.6), Vector3(0, 8.1, 3.9))
	kit.box(red, Vector3(50.04, 0.12, 0.04), Vector3(0, 8.0, -3.42))
	for i in 5:
		var x := -18.0 + 9.0 * i
		kit.box(steel, Vector3(2.2, 1.1, 1.4), Vector3(x, 8.85, 7.0))
		kit.box(dark, Vector3(1.9, 0.7, 0.04), Vector3(x, 8.85, 6.28))
	_pit_back(kit)
	_control_tower(kit, at)
	for i in 3:
		_timing_stand(kit, at, Vector3(-14.0 + 14.0 * i, 0, -8.1))
	kit.commit(self)
	_garage_tyres(at)
	for i in 6:
		_flag(at * Vector3(-20 + 8 * i, 8.3, -2.6), 3.6, i)


func _pit_back(kit: Kit) -> void:
	kit.box(dark, Vector3(48.5, 0.6, 0.06), Vector3(0, 0.3, 10.17))
	kit.box(blue, Vector3(48.5, 0.5, 0.06), Vector3(0, 3.7, 10.17))
	for i in 8:
		var x := -21.0 + BAY * i
		kit.box(dark, Vector3(1.1, 2.2, 0.08), Vector3(x - 1.6, 1.1, 10.17))
		kit.box(glass, Vector3(2.4, 0.8, 0.08), Vector3(x + 1.0, 2.5, 10.17))
		kit.box(glass, Vector3(4.2, 1.4, 0.08), Vector3(x, 6.5, 10.02))
		for j in 4:
			kit.box(steel, Vector3(0.07, 1.5, 0.12), Vector3(x - 2.1 + 1.4 * j, 6.5, 10.03))
		kit.tube(steel, Vector3(x + 2.8, 0.1, 10.3), Vector3(x + 2.8, 7.9, 10.3), 0.06)
	kit.box(steel, Vector3(1.8, 1.3, 0.8), Vector3(4, 0.65, 10.8))
	kit.box(steel, Vector3(1.8, 1.3, 0.8), Vector3(-14, 0.65, 10.8))
	for i in 25:
		kit.box(rail, Vector3(0.05, 1.0, 0.05), Vector3(-24.2 + 48.4 * i / 24.0, 5.1, 11.4))
	kit.tube(rail, Vector3(-24.3, 5.6, 11.4), Vector3(24.3, 5.6, 11.4), 0.035)
	kit.tube(rail, Vector3(-24.3, 5.1, 11.4), Vector3(24.3, 5.1, 11.4), 0.015, 4)
	kit.box(blue, Vector3(0.06, 0.5, 10.3), Vector3(24.24, 3.7, 5.0))
	kit.box(dark, Vector3(0.06, 0.6, 10.3), Vector3(24.24, 0.3, 5.0))
	kit.box(dark, Vector3(0.08, 2.2, 1.1), Vector3(24.24, 1.1, 8.2))
	for i in 3:
		kit.box(glass, Vector3(0.08, 1.5, 2.2), Vector3(24.24, 6.4, 1.8 + 3.0 * i))
		for edge: float in [-1.1, 0.0, 1.1]:
			kit.box(steel, Vector3(0.12, 1.56, 0.07), Vector3(24.24, 6.4, 1.8 + 3.0 * i + edge))
	kit.box(dark, Vector3(0.06, 1.1, 6.6), Vector3(24.24, 2.5, 3.8))
	kit.sign_face(boards, Vector3(24.28, 2.5, 3.8), Vector2(6.4, 1.0), brand(12), Basis(Vector3.UP, -PI / 2.0))
	kit.sign_face(signs, Vector3(8, 3.7, 10.21), Vector2(4.0, 0.5), Rect2(1024, 1688, 1024, 128), Basis(Vector3.UP, PI))


func _garage(kit: Kit, x: float, colour: Material) -> void:
	kit.box(colour, Vector3(5.56, 1.1, 0.05), Vector3(x, 1.6, 9.8))
	kit.box(dark, Vector3(3.2, 0.06, 0.7), Vector3(x + 0.9, 0.95, 9.4))
	for i in 3:
		kit.box(colour if i % 2 else steel, Vector3(0.85, 0.88, 0.6), Vector3(x - 0.1 + 0.95 * i, 0.5, 9.4))
		for drawer in 4:
			kit.box(dark, Vector3(0.75, 0.02, 0.02), Vector3(x - 0.1 + 0.95 * i, 0.25 + 0.2 * drawer, 9.09))
	for level in 3:
		kit.box(steel, Vector3(1.4, 0.04, 0.5), Vector3(x - 1.9, 0.7 + 0.7 * level, 9.5))
		for i in 3:
			kit.box([white, dark, blue][(i + level) % 3], Vector3(0.32, 0.3, 0.35), Vector3(x - 2.35 + 0.45 * i, 0.88 + 0.7 * level, 9.45))
	kit.sign_face(signs, Vector3(x + 1.4, 2.6, 9.7), Vector2(2.0, 0.7), Rect2(768, 728, 1280, 320))
	for z: float in [2.0, 5.0, 8.0]:
		kit.box(lamp, Vector3(4.2, 0.05, 0.14), Vector3(x, 4.1, z))


func _garage_tyres(at: Transform3D) -> void:
	var tyre: ArrayMesh = preload("res://assets/old_tyre/old_tyre.res")
	var spots: Array[Transform3D] = []
	for i: int in [0, 1, 3, 4, 6, 7]:
		for stack in 3:
			for level in 4:
				var lay := Basis(Vector3.UP, i + level * 1.3) * Basis(Vector3.RIGHT, PI / 2.0)
				spots.append(at * Transform3D(lay, Vector3(-23.2 + BAY * i + 0.05 * (level % 2), 0.12 + 0.18 * level, 8.6 - 0.75 * stack)))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tyre
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	add_child(node)


func _control_tower(kit: Kit, at: Transform3D) -> void:
	var x := -28.4
	kit.box(white, Vector3(8, 8.4, 9), Vector3(x, 4.2, 5.0))
	_solid(at, Vector3(8, 8.4, 9), Vector3(x, 4.2, 5.0))
	kit.box(blue, Vector3(8.04, 0.5, 9.04), Vector3(x, 4.4, 5.0))
	for level in 2:
		kit.box(glass, Vector3(6.6, 1.5, 0.06), Vector3(x, 2.4 + 4.0 * level, 0.49))
		kit.box(glass, Vector3(0.06, 1.5, 7.4), Vector3(x - 4.0, 2.4 + 4.0 * level, 5.0))
		for i in 5:
			kit.box(dark, Vector3(0.07, 1.56, 0.1), Vector3(x - 3.3 + 1.65 * i, 2.4 + 4.0 * level, 0.46))
	kit.box(concrete, Vector3(9.8, 0.3, 11), Vector3(x, 8.5, 4.6))
	kit.box(glass, Vector3(8.6, 2.3, 9.8), Vector3(x, 9.8, 4.6))
	for i in 7:
		for z: float in [-0.32, 9.52]:
			kit.box(white, Vector3(0.1, 2.3, 0.1), Vector3(x - 4.3 + 8.6 * i / 6.0, 9.8, z))
		for side: float in [-4.32, 4.32]:
			kit.box(white, Vector3(0.1, 2.3, 0.1), Vector3(x + side, 9.8, -0.3 + 9.8 * i / 6.0))
	kit.box(white, Vector3(10.2, 0.5, 11.4), Vector3(x, 11.15, 4.6))
	kit.sign_face(signs, Vector3(x, 11.15, -1.12), Vector2(3.6, 0.45), Rect2(0, 1688, 1024, 128))
	kit.railing(rail, Vector3(x - 4.8, 8.6, -0.8), Vector3(x + 4.8, 8.6, -0.8))
	for i in 3:
		kit.tube(rail, Vector3(x - 2 + 2 * i, 11.4, 7), Vector3(x - 2 + 2 * i, 13.4 + 0.8 * i, 7), 0.03)


func _timing_stand(kit: Kit, at: Transform3D, foot: Vector3) -> void:
	kit.box(dark, Vector3(3.4, 0.25, 1.5), foot + Vector3(0, 0.16, 0))
	kit.box(white, Vector3(3.2, 0.9, 0.5), foot + Vector3(0, 0.72, -0.45))
	kit.box(red, Vector3(3.22, 0.18, 0.52), foot + Vector3(0, 0.95, -0.45))
	for side: float in [-1.6, 1.6]:
		kit.beam(dark, foot + Vector3(side, 0.2, 0.6), foot + Vector3(side, 2.5, 0.1), 0.09)
		kit.beam(dark, foot + Vector3(side, 0.2, -0.6), foot + Vector3(side, 2.5, -0.5), 0.07)
	kit.beam(white, foot + Vector3(0, 2.62, 0.95), foot + Vector3(0, 2.45, -0.95), 3.7, 0.09)
	for i in 3:
		var middle := foot + Vector3(-1.05 + 1.05 * i, 1.55, -0.4)
		kit.box(dark, Vector3(0.95, 0.56, 0.05), middle)
		kit.sign_face(signs, middle + Vector3(0, 0, 0.03), Vector2(0.88, 0.48), Rect2(768, 728, 1100, 320), Basis(Vector3.UP, PI))
	for i in 3:
		kit.box(dark, Vector3(0.4, 0.06, 0.4), foot + Vector3(-1.05 + 1.05 * i, 0.85, 0.3))
		kit.tube(rail, foot + Vector3(-1.05 + 1.05 * i, 0.28, 0.3), foot + Vector3(-1.05 + 1.05 * i, 0.85, 0.3), 0.03)
	_solid(at, Vector3(3.5, 2.6, 1.6), foot + Vector3(0, 1.3, 0))


func _gantry(at: Transform3D) -> void:
	var kit := Kit.new()
	kit.place = at
	for x: float in [-12.7, 12.3]:
		kit.box(concrete, Vector3(1.5, 0.35, 1.5), Vector3(x, 0.17, 0))
		kit.truss(steel, Vector3(x, 0.3, 0), Vector3(x, 7.9, 0), 0.8, 0.12)
		_solid(at, Vector3(1.5, 4.0, 1.5), Vector3(x, 2.0, 0))
	kit.truss(steel, Vector3(-13.1, 7.4, 0), Vector3(12.7, 7.4, 0), 1.1, 0.13)
	for face: Array in [[-0.64, Basis(), Rect2(0, 0, 2048, 200)], [0.64, Basis(Vector3.UP, PI), Rect2(0, 200, 2048, 200)]]:
		kit.box(dark, Vector3(16.1, 1.66, 0.06), Vector3(0, 7.4, face[0] * 0.95))
		kit.sign_face(signs, Vector3(0, 7.4, face[0] * 1.0 - signf(-face[0]) * 0.01), Vector2(16, 1.56), face[2], face[1])
	var unlit := StandardMaterial3D.new()
	unlit.albedo_color = Color(0.2, 0.012, 0.01)
	unlit.roughness = 0.15
	kit.box(black, Vector3(4.4, 1.15, 0.2), Vector3(0, 5.9, -0.2))
	for i in 5:
		for level in 2:
			var middle := Vector3(-1.7 + 0.85 * i, 5.64 + 0.52 * level, -0.32)
			kit.box(unlit, Vector3(0.3, 0.3, 0.04), middle + Vector3(0, 0, 0.0))
			kit.box(unlit, Vector3(0.3, 0.3, 0.04), middle, Basis(Vector3.BACK, PI / 4.0))
			kit.box(black, Vector3(0.44, 0.03, 0.24), middle + Vector3(0, 0.23, -0.1))
	for x: float in [-1.6, 1.6]:
		kit.tube(dark, Vector3(x, 6.4, -0.2), Vector3(x, 6.9, -0.2), 0.04)
	for i in 6:
		var x := -10.5 + 4.2 * i
		kit.box(dark, Vector3(0.5, 0.36, 0.3), Vector3(x, 6.65, -0.7), Basis(Vector3.RIGHT, -0.4))
	kit.commit(self)


func _footbridge(at: Transform3D) -> void:
	var kit := Kit.new()
	kit.place = at
	kit.box(concrete, Vector3(33, 0.22, 2.2), Vector3(0, 5.9, 0))
	for z: float in [-1.1, 1.1]:
		for high: float in [5.8, 7.5]:
			kit.beam(steel, Vector3(-16.5, high, z), Vector3(16.5, high, z), 0.16, 0.2)
		for i in 22:
			var x := -16.5 + 1.5 * i
			kit.beam(steel, Vector3(x, 5.8, z), Vector3(x, 7.5, z), 0.08)
			kit.tube(steel, Vector3(x + 1.5 * (i % 2), 5.85, z), Vector3(x + 1.5 * (1 - i % 2), 7.45, z), 0.035, 5)
		var way := signf(z)
		kit.box(dark, Vector3(16.1, 1.66, 0.05), Vector3(0, 6.7, z + 0.13 * way))
		kit.sign_face(signs, Vector3(0, 6.7, z + 0.17 * way), Vector2(16, 1.56), Rect2(0, 400, 2048, 200), Basis(Vector3.UP, PI if z > 0.0 else 0.0))
	for end: float in [-1.0, 1.0]:
		for x: float in [13.4, 16.3]:
			for z: float in [-1.0, 1.0]:
				kit.beam(steel, Vector3(x * end, 0, z), Vector3(x * end, 5.8, z), 0.22)
			kit.tube(steel, Vector3(x * end, 0.4, -1), Vector3(x * end, 5.6, 1), 0.04)
		for z: float in [-1.0, 1.0]:
			kit.tube(steel, Vector3(13.4 * end, 0.4, z), Vector3(16.3 * end, 5.6, z), 0.04)
		_solid(at, Vector3(3.4, 5.6, 2.4), Vector3(14.85 * end, 2.8, 0))
		for step in 30:
			kit.box(steel, Vector3(0.34, 0.05, 1.8), Vector3((16.7 + 0.3 * step) * end, 5.85 - 0.195 * (step + 1), 0))
		for z: float in [-0.95, 0.95]:
			kit.beam(steel, Vector3(16.5 * end, 5.75, z), Vector3(25.6 * end, -0.1, z), 0.08, 0.25)
			kit.railing(rail, Vector3(16.5 * end, 5.9, z), Vector3(25.6 * end, 0.0, z), 1.05, 1.5)
	kit.commit(self)
