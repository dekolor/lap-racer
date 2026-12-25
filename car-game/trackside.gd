extends Node3D

const Kit := preload("res://kit.gd")
const Buildings := preload("res://buildings.gd")
const KERB_EDGE := 7.38
const RAIL := -11.0
const FENCE := -11.95

var track: Node3D
var noise: Texture2D
var bend := PackedFloat32Array()
var pit := [PackedFloat32Array(), PackedFloat32Array()]
var tarmac := [PackedFloat32Array(), PackedFloat32Array()]
var gravel := [PackedFloat32Array(), PackedFloat32Array()]
var corners: Array[Vector3i] = []


func build(on_track: Node3D) -> void:
	track = on_track
	noise = track.noise_texture
	_measure()
	_build_ground()
	_build_fence()
	_build_boards()
	_build_marshal_posts()
	_build_brake_boards()
	_build_masts()
	_build_pit_signs()


func covered(offset: float, x: float) -> bool:
	var i := posmod(int(offset), bend.size())
	if x > 0.0 and pit[1][i] > pit[0][i] and x > pit[0][i] - 0.1 and x < pit[1][i] + 0.3:
		return true
	var side := 0 if x > 0.0 else 1
	return absf(x) > KERB_EDGE - 0.2 and absf(x) < maxf(tarmac[side][i], gravel[side][i]) + 0.05


func in_pit_lane(point: Vector3) -> bool:
	if Buildings.GARAGE_FLOOR.has_point(Vector2(point.x, point.z)):
		return true
	var offset: float = track.progress_of(point)
	var i := posmod(int(offset), bend.size())
	var x: float = (track.pose_at(offset).affine_inverse() * point).x
	return pit[1][i] - pit[0][i] > 0.1 and x > pit[0][i] - 0.1 and x < pit[1][i]


func _from_start(i: int) -> float:
	return i if i < track.length / 2.0 else i - track.length


func _measure() -> void:
	var metres := int(track.length)
	for i in metres:
		var before: Transform3D = track.pose_at(i - 10.0)
		var after: Transform3D = track.pose_at(i + 10.0)
		bend.append(before.basis.z.signed_angle_to(after.basis.z, Vector3.UP))
	var rough := FastNoiseLite.new()
	rough.frequency = 0.21
	for i in metres:
		var u := _from_start(i)
		var open := smoothstep(-46.0, -34.0, u) * (1.0 - smoothstep(30.0, 46.0, u))
		var wide := smoothstep(-64.0, -36.0, u) * (1.0 - smoothstep(34.0, 58.0, u))
		pit[0].append(lerpf(KERB_EDGE, 11.4, open))
		pit[1].append(lerpf(KERB_EDGE, 22.2, wide))
		var by_pits := u > -72.0 and u < 66.0
		for side in 2:
			var outside := smoothstep(0.2, 0.4, bend[i] if side == 1 else -bend[i])
			var inside := smoothstep(0.25, 0.45, -bend[i] if side == 1 else bend[i])
			if side == 0 and by_pits:
				outside = 0.0
				inside = 0.0
			var paved := KERB_EDGE + 1.25 * outside + 0.9 * inside
			var room := 2.35 if side == 1 else 6.5
			tarmac[side].append(paved)
			gravel[side].append(paved + room * outside + 0.18 * rough.get_noise_1d(i + 900.0 * side) * step(0.3, outside) * side)
	var i := 0
	while i < metres:
		if absf(bend[i]) > 0.32:
			var from := i
			while i < metres and absf(bend[i]) > 0.32 and signf(bend[i]) == signf(bend[from]):
				i += 1
			if i - from > 8:
				corners.append(Vector3i(from, i, 1 if bend[from] > 0.0 else 0))
		i += 1


func step(edge: float, value: float) -> float:
	return 1.0 if value >= edge else 0.0


func _paving(tint: Vector3, scale_by: float, grey: float, raked := 0.0, scan := "res://assets/asphalt_track/asphalt_track_%s_2k.jpg", colour := "diffuse") -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://paving.gdshader")
	material.set_shader_parameter("noise", noise)
	material.set_shader_parameter("ground_colour", load(scan % colour))
	material.set_shader_parameter("ground_normal", load(scan % "nor_gl"))
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("scale", scale_by)
	material.set_shader_parameter("grey", grey)
	material.set_shader_parameter("raked", raked)
	return material


func _build_ground() -> void:
	var worn := _paving(Vector3(4.6, 4.6, 4.7), 0.42, 0.85)
	var stones := _paving(Vector3(0.5, 0.465, 0.405), 0.45, 0.15, 1.0, "res://assets/gravel_floor_02/gravel_floor_02_%s_1k.jpg", "diff")
	var paint := Kit.paint(noise, Color(0.8, 0.8, 0.76), 0.6, 0.0, 0.0, 0.45)
	var full := PackedFloat32Array()
	full.resize(bend.size())
	full.fill(KERB_EDGE - 0.08)
	_strip(worn, pit[0], pit[1], 0.022, 1.0)
	for side in 2:
		var way := 1.0 if side == 0 else -1.0
		_strip(worn, full, tarmac[side], 0.018, way)
		_strip(stones, tarmac[side], gravel[side], 0.026, way)
	var lines := [[0.25, 0.37], [4.6, 4.72]]
	for line: Array in lines:
		var a := PackedFloat32Array()
		var b := PackedFloat32Array()
		for i in bend.size():
			var beside_garages: bool = pit[0][i] > 11.3
			var room: bool = pit[1][i] - pit[0][i] > line[1] + 0.3 and (line[0] < 1.0 or beside_garages)
			a.append(pit[0][i] + line[0])
			b.append(pit[0][i] + line[1] if room else 0.0)
		_strip(paint, a, b, 0.028, 1.0)
	var kit := Kit.new()
	for garage in 8:
		var z := -22.0 + 6.0 * garage
		for edge: float in [-2.4, 2.4]:
			_mark(kit, paint, Vector2(-43.9, z + edge), Vector2(2.9, 0.1))
		_mark(kit, paint, Vector2(-45.3, z), Vector2(0.1, 4.8))
	kit.commit(self, 0.0, false)


func _mark(kit: Kit, material: Material, middle: Vector2, size: Vector2) -> void:
	var half := size / 2.0
	kit.quad(material, Vector3(middle.x - half.x, 0.031, middle.y + half.y), Vector3(middle.x - half.x, 0.031, middle.y - half.y),
		Vector3(middle.x + half.x, 0.031, middle.y - half.y), Vector3(middle.x + half.x, 0.031, middle.y + half.y))


func _strip(material: Material, near: PackedFloat32Array, far: PackedFloat32Array, high: float, way: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metres := bend.size()
	var used := false
	for i in metres:
		var j := (i + 1) % metres
		if far[i] - near[i] < 0.03 and far[j] - near[j] < 0.03:
			continue
		used = true
		var a: Transform3D = track.pose_at(track.length * i / metres)
		var b: Transform3D = track.pose_at(track.length * j / metres)
		var points := [
			a * Vector3(near[i] * way, high, 0), a * Vector3(maxf(far[i], near[i]) * way, high, 0),
			b * Vector3(maxf(far[j], near[j]) * way, high, 0), b * Vector3(near[j] * way, high, 0)]
		var uvs := [Vector2(near[i], i), Vector2(far[i], i), Vector2(far[j], i + 1), Vector2(near[j], i + 1)]
		for index: int in ([0, 1, 2, 0, 2, 3] if way > 0.0 else [2, 1, 0, 3, 2, 0]):
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[index])
			st.add_vertex(points[index])
	if not used:
		return
	st.generate_tangents()
	st.set_material(material)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _fenced(offset: float) -> bool:
	var u := _from_start(posmod(int(offset), bend.size()))
	if u > -48.0 and u < 48.0:
		return true
	for corner in corners:
		if corner.z == 1 and offset > corner.x - 12.0 and offset < corner.y + 10.0:
			return true
	return false


func _build_fence() -> void:
	var steel := Kit.paint(noise, Color(0.6, 0.62, 0.63), 0.5, 0.4, 0.0, 0.25)
	var mesh_material := ShaderMaterial.new()
	mesh_material.shader = preload("res://fence.gdshader")
	mesh_material.render_priority = -1
	var frame := Kit.new()
	var wire := Kit.new()
	var panels := int(track.length / 3.0)
	for i in panels:
		var from: float = track.length * i / panels
		if not _fenced(from):
			continue
		var a: Transform3D = track.pose_at(from).translated_local(Vector3(FENCE, 0, 0))
		var b: Transform3D = track.pose_at(from + track.length / panels).translated_local(Vector3(FENCE, 0, 0))
		var last := not _fenced(from + track.length / panels)
		for pose: Transform3D in ([a, b] if last else [a]):
			frame.beam(steel, pose * Vector3(-0.05, 0, 0), pose * Vector3(-0.05, 3.1, 0), 0.09)
			frame.beam(steel, pose * Vector3(-0.05, 3.08, 0), pose * Vector3(0.6, 3.75, 0), 0.08)
		for spot: Vector2 in [Vector2(0, 0.5), Vector2(0, 1.4), Vector2(0, 2.3), Vector2(0, 3.1), Vector2(0.6, 3.75)]:
			frame.tube(steel, a * Vector3(spot.x, spot.y, 0), b * Vector3(spot.x, spot.y, 0), 0.012, 3)
		var wide := a.origin.distance_to(b.origin)
		wire.quad(mesh_material, a * Vector3(0, 0.1, 0), a * Vector3(0, 3.1, 0), b * Vector3(0, 3.1, 0), b * Vector3(0, 0.1, 0), Rect2(from, 0, wide, 3.0))
		wire.quad(mesh_material, a * Vector3(0, 3.1, 0), a * Vector3(0.6, 3.75, 0), b * Vector3(0.6, 3.75, 0), b * Vector3(0, 3.1, 0), Rect2(from, 3.0, wide, 0.9))
	frame.commit(self)
	wire.commit(self, 0.0, false)


func _build_boards() -> void:
	var picture := Kit.printed(preload("res://assets/signs/boards.png"))
	var backing := Kit.paint(noise, Color(0.3, 0.31, 0.32), 0.6, 0.2)
	var kit := Kit.new()
	var places := int(track.length / 6.6)
	for i in places:
		var offset: float = track.length * (i + 0.5) / places
		if not _fenced(offset) and (i / 3) % 3 != 0:
			continue
		var pose: Transform3D = track.pose_at(offset)
		kit.place = pose.translated_local(Vector3(RAIL - 0.3, 0, 0)).rotated_local(Vector3.UP, -PI / 2.0)
		kit.box(backing, Vector3(6.45, 1.02, 0.06), Vector3(0, 1.36, 0.05))
		kit.sign_face(picture, Vector3(0, 1.36, 0.012), Vector2(6.4, 1.0), Buildings.brand((i / 3) * 7))
		for x: float in [-2.4, 0.0, 2.4]:
			kit.beam(backing, Vector3(x, 0, 0.14), Vector3(x, 1.8, 0.1), 0.07)
			kit.beam(backing, Vector3(x, 1.5, 0.12), Vector3(x, 0, 0.55), 0.05)
	kit.commit(self)


func _build_marshal_posts() -> void:
	var signs := Kit.printed(Kit.SIGNS)
	var white := Kit.paint(noise, Color(0.82, 0.83, 0.82), 0.55)
	var orange := Kit.paint(noise, Color(0.85, 0.27, 0.03), 0.5)
	var dark := Kit.paint(noise, Color(0.1, 0.11, 0.12), 0.5, 0.2)
	var steel := Kit.paint(noise, Color(0.6, 0.62, 0.63), 0.5, 0.4)
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.02, 0.2, 0.05)
	green.emission_enabled = true
	green.emission = Color(0.1, 1.0, 0.25)
	green.emission_energy_multiplier = 1.6
	var kit := Kit.new()
	var number := 0
	for corner in corners:
		var pose: Transform3D = track.pose_at(corner.x - 4.0)
		kit.place = pose.translated_local(Vector3(RAIL - 3.0, 0, 0)).rotated_local(Vector3.UP, -PI / 2.0)
		if _building_near(kit.place.origin):
			continue
		kit.box(steel, Vector3(2.8, 0.12, 2.2), Vector3(0, 0.9, 0))
		for x: float in [-1.3, 1.3]:
			for z: float in [-1.0, 1.0]:
				kit.beam(steel, Vector3(x, 0, z), Vector3(x, 3.1, z), 0.08)
		kit.box(orange, Vector3(2.7, 1.0, 0.06), Vector3(0, 1.45, -1.0))
		kit.box(white, Vector3(2.7, 2.1, 0.06), Vector3(0, 2.0, 1.0))
		for x: float in [-1.32, 1.32]:
			kit.box(white, Vector3(0.05, 1.2, 1.95), Vector3(x, 1.55, 0))
		kit.box(white, Vector3(3.2, 0.1, 2.7), Vector3(0, 3.15, 0), Basis(Vector3.RIGHT, -0.06))
		kit.sign_face(signs, Vector3(0.75, 1.45, -1.04), Vector2(0.9, 0.9), Rect2(256 * (number % 8), 1176, 256, 256))
		kit.beam(dark, Vector3(-2.2, 0, -1.6), Vector3(-2.2, 3.0, -1.6), 0.1)
		kit.box(dark, Vector3(1.1, 1.1, 0.12), Vector3(-2.2, 3.3, -1.6))
		for i in 25:
			if i % 5 in [0, 4] or i / 5 in [0, 4]:
				kit.box(green, Vector3(0.12, 0.12, 0.02), Vector3(-2.2 - 0.4 + 0.2 * (i % 5), 2.9 + 0.2 * (i / 5), -1.67))
		number += 1
	kit.commit(self)


func _building_near(spot: Vector3) -> bool:
	return spot.x < -68.0 and absf(spot.z - 4.0) < 32.0


func _build_brake_boards() -> void:
	var signs := Kit.printed(Kit.SIGNS)
	var post := Kit.paint(noise, Color(0.3, 0.31, 0.32), 0.6, 0.2)
	var kit := Kit.new()
	for corner in corners:
		if corner.y - corner.x < 24:
			continue
		for i: int in [1, 2]:
			var back: float = [150.0, 100.0, 50.0][i] * 0.5
			kit.place = track.pose_at(corner.x - back).translated_local(Vector3(RAIL - 0.55, 0, 0))
			kit.box(post, Vector3(0.94, 1.17, 0.05), Vector3(0, 2.75, 0.04))
			kit.sign_face(signs, Vector3(0, 2.75, 0.0), Vector2(0.9, 1.125), Rect2(256 * i, 728, 256, 320))
			for x: float in [-0.3, 0.3]:
				kit.beam(post, Vector3(x, 0, 0.09), Vector3(x, 3.2, 0.09), 0.06)
	kit.commit(self)


func _build_masts() -> void:
	var steel := Kit.paint(noise, Color(0.6, 0.62, 0.64), 0.45, 0.4, 0.0, 0.2)
	var dark := Kit.paint(noise, Color(0.1, 0.11, 0.12), 0.5, 0.2)
	var face := StandardMaterial3D.new()
	face.albedo_color = Color(0.75, 0.78, 0.8)
	face.metallic = 0.7
	face.roughness = 0.15
	var kit := Kit.new()
	for offset: float in [-62.0, 58.0, 128.0, 205.0, 262.0, 330.0, 455.0]:
		kit.place = track.pose_at(offset).translated_local(Vector3(RAIL - 4.2, 0, 0)).rotated_local(Vector3.UP, -PI / 2.0)
		kit.box(dark, Vector3(0.9, 0.5, 0.9), Vector3(0, 0.25, 0))
		kit.tube(steel, Vector3(0, 0.4, 0), Vector3(0, 9, 0), 0.16, 10)
		kit.tube(steel, Vector3(0, 9, 0), Vector3(0, 17, 0), 0.11, 10)
		for level in 2:
			kit.beam(steel, Vector3(-1.7, 16.2 + 0.9 * level, -0.15), Vector3(1.7, 16.2 + 0.9 * level, -0.15), 0.1)
			for i in 4:
				var middle := Vector3(-1.5 + i, 16.2 + 0.9 * level, -0.45)
				var turn := Basis(Vector3.RIGHT, -0.5)
				kit.box(dark, Vector3(0.7, 0.6, 0.35), middle, turn)
				kit.box(face, Vector3(0.6, 0.5, 0.02), middle + turn * Vector3(0, 0, -0.18), turn)
		for side: float in [-0.35, 0.35]:
			kit.box(dark, Vector3(0.3, 0.45, 0.5), Vector3(side, 6.0, -0.2), Basis(Vector3.UP, -side * 2.0))
	kit.commit(self)


func _build_pit_signs() -> void:
	var signs := Kit.printed(Kit.SIGNS)
	var post := Kit.paint(noise, Color(0.55, 0.57, 0.58), 0.5, 0.4)
	var kit := Kit.new()
	for item: Array in [[-55.0, 12.7, Rect2(0, 1432, 512, 256), 1.8], [-37.0, 9.4, Rect2(1024, 1432, 256, 256), 0.8], [36.0, 9.2, Rect2(512, 1432, 512, 256), 1.8]]:
		kit.place = track.pose_at(item[0]).translated_local(Vector3(item[1], 0, 0))
		var size := Vector2(item[3], 0.85)
		kit.box(post, Vector3(size.x + 0.04, size.y + 0.04, 0.04), Vector3(0, 1.75, 0.03))
		kit.sign_face(signs, Vector3(0, 1.75, 0), size, item[2])
		for x: float in [-0.3, 0.3]:
			kit.tube(post, Vector3(x, 0, 0.08), Vector3(x, 2.1, 0.08), 0.03)
	kit.commit(self)
