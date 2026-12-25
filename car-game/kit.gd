extends RefCounted

class Part:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()

const SIGNS := preload("res://assets/signs/signs.png")

var place := Transform3D.IDENTITY
var _parts := {}


static func paint(noise: Texture2D, colour: Color, roughness := 0.6, metal := 0.0, ribs := 0.0, dirt := 0.35) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://structure.gdshader")
	material.set_shader_parameter("noise", noise)
	material.set_shader_parameter("colour", colour)
	material.set_shader_parameter("base_roughness", roughness)
	material.set_shader_parameter("metal", metal)
	material.set_shader_parameter("ribs", ribs)
	material.set_shader_parameter("dirt", dirt)
	return material


static func printed(texture: Texture2D, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.roughness = 0.5
	material.metallic_specular = 0.3
	if glow > 0.0:
		material.emission_enabled = true
		material.emission_texture = texture
		material.emission_energy_multiplier = glow
	return material


func quad(material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv := Rect2(0, 0, 1, 1)) -> void:
	if not _parts.has(material):
		_parts[material] = Part.new()
	var part: Part = _parts[material]
	var normal := (place.basis * (c - a).cross(b - a)).normalized()
	var points := [place * a, place * b, place * c, place * d]
	var uvs := [Vector2(uv.position.x, uv.end.y), uv.position, Vector2(uv.end.x, uv.position.y), uv.end]
	for i: int in [0, 1, 2, 0, 2, 3]:
		part.points.append(points[i])
		part.normals.append(normal)
		part.uvs.append(uvs[i])


func sign_face(material: StandardMaterial3D, middle: Vector3, size: Vector2, area: Rect2, turn := Basis()) -> void:
	var picture := material.albedo_texture.get_size()
	var right := turn * Vector3(-size.x / 2.0, 0, 0)
	var up := turn * Vector3(0, size.y / 2.0, 0)
	quad(material, middle - right - up, middle - right + up, middle + right + up, middle + right - up,
		Rect2(area.position / picture, area.size / picture))


func box(material: Material, size: Vector3, at: Vector3, turn := Basis()) -> void:
	var half := size / 2.0
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			n[axis] = half[axis] * way
			u[(axis + 1) % 3] = half[(axis + 1) % 3]
			v[(axis + 2) % 3] = half[(axis + 2) % 3] * way
			quad(material, at + turn * (n - u - v), at + turn * (n - u + v), at + turn * (n + u + v), at + turn * (n + u - v))


func beam(material: Material, from: Vector3, to: Vector3, wide: float, deep := 0.0) -> void:
	box(material, Vector3(wide, deep if deep > 0.0 else wide, from.distance_to(to)), (from + to) / 2.0, _along(from, to))


func tube(material: Material, from: Vector3, to: Vector3, radius: float, sides := 6) -> void:
	var turn := _along(from, to)
	for i in sides:
		var a := turn * Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0) * radius
		var b := turn * Vector3(cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides), 0) * radius
		quad(material, from + a, from + b, to + b, to + a)


func railing(material: Material, from: Vector3, to: Vector3, tall := 1.05, spacing := 1.5) -> void:
	var up := Vector3.UP * tall
	tube(material, from + up, to + up, 0.03)
	tube(material, from + up * 0.66, to + up * 0.66, 0.016, 4)
	tube(material, from + up * 0.33, to + up * 0.33, 0.016, 4)
	var posts := maxi(int(from.distance_to(to) / spacing), 1)
	for i in posts + 1:
		var foot := from.lerp(to, float(i) / posts)
		tube(material, foot, foot + up, 0.024, 4)


func truss(material: Material, from: Vector3, to: Vector3, wide: float, chord := 0.09) -> void:
	var turn := _along(from, to)
	var bays := maxi(roundi(from.distance_to(to) / wide), 1)
	var ring: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		ring.append(turn * Vector3(corner.x, corner.y, 0) * wide / 2.0)
	for i in 4:
		tube(material, from + ring[i], to + ring[i], chord / 2.0, 6)
		for bay in bays:
			var a := from.lerp(to, float(bay) / bays)
			var b := from.lerp(to, float(bay + 1) / bays)
			var swap := (bay + i) % 2
			tube(material, a + ring[(i + swap) % 4], b + ring[(i + 1 - swap) % 4], chord * 0.28, 4)
			tube(material, b + ring[i], b + ring[(i + 1) % 4], chord * 0.28, 4)


func commit(parent: Node3D, seen_to := 0.0, shadows := true) -> void:
	for material: Material in _parts:
		var part: Part = _parts[material]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part.points
		arrays[Mesh.ARRAY_NORMAL] = part.normals
		arrays[Mesh.ARRAY_TEX_UV] = part.uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.visibility_range_end = seen_to
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	_parts.clear()


func _along(from: Vector3, to: Vector3) -> Basis:
	var ahead := (to - from).normalized()
	return Basis.looking_at(ahead, Vector3.RIGHT if absf(ahead.y) > 0.99 else Vector3.UP)
