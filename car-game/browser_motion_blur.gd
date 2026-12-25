extends MeshInstance3D

const SHUTTER_SECONDS := 1.0 / 60.0

var _material := ShaderMaterial.new()


func _init() -> void:
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_material.shader = preload("res://browser_motion_blur.gdshader")
	_material.render_priority = Material.RENDER_PRIORITY_MIN
	sheet.material = _material
	mesh = sheet
	layers = 2
	extra_cull_margin = 16384.0
	cast_shadow = SHADOW_CASTING_SETTING_OFF


func expose(now: Transform3D, before: Transform3D, car: Transform3D, camera: Camera3D, delta: float) -> void:
	visible = now != before
	_material.set_shader_parameter("to_before", Projection(before.affine_inverse() * now))
	_material.set_shader_parameter("to_car", Projection(car.affine_inverse() * camera.global_transform))
	_material.set_shader_parameter("exposure", SHUTTER_SECONDS / maxf(delta, 0.00001))
