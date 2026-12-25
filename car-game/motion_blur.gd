extends CompositorEffect

const SHUTTER_SECONDS := 1.0 / 60.0
const PREPARE := preload("res://motion_blur_prepare.glsl")
const BLUR := preload("res://motion_blur.glsl")

var _settings := PackedFloat32Array()
var _rd: RenderingDevice
var _sampler: RID
var _shaders: Array[RID] = []
var _pipelines: Array[RID] = []


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	RenderingServer.call_on_render_thread(_set_up)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for rid: RID in _shaders + [_sampler]:
			if rid.is_valid():
				_rd.free_rid(rid)


func expose(now: Transform3D, before: Transform3D, car: Transform3D, camera: Camera3D, delta: float) -> void:
	var settings := PackedFloat32Array()
	for matrix: Transform3D in [before.affine_inverse() * now, car.affine_inverse() * camera.global_transform]:
		for row in 3:
			settings.append_array([matrix.basis.x[row], matrix.basis.y[row], matrix.basis.z[row], matrix.origin[row]])
	settings.append_array([camera.near, camera.far, tan(deg_to_rad(camera.fov) / 2.0), SHUTTER_SECONDS / maxf(delta, 0.00001)])
	_settings = settings


func _set_up() -> void:
	_rd = RenderingServer.get_rendering_device()
	if not _rd:
		return
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(state)
	for file: RDShaderFile in [PREPARE, BLUR]:
		var shader := _rd.shader_create_from_spirv(file.get_spirv())
		_shaders.append(shader)
		_pipelines.append(_rd.compute_pipeline_create(shader))


func _render_callback(_type: int, data: RenderData) -> void:
	if not _rd or _settings.is_empty():
		return
	var settings := _settings.to_byte_array()
	_settings = PackedFloat32Array()
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var picture := _scratch(buffers, &"picture", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	var movement := _scratch(buffers, &"movement", RenderingDevice.DATA_FORMAT_R16G16_SFLOAT)
	var colour := buffers.get_color_layer(0)
	_run(0, size, [_read(0, colour), _read(1, buffers.get_depth_layer(0)), _write(2, picture), _write(3, movement)], settings)
	_run(1, size, [_read(0, picture), _read(1, movement), _write(2, colour)])


func _scratch(buffers: RenderSceneBuffersRD, id: StringName, format: RenderingDevice.DataFormat) -> RID:
	var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	return buffers.create_texture(&"motion_blur", id, format, usage,
		RenderingDevice.TEXTURE_SAMPLES_1, buffers.get_internal_size(), 1, 1, true, false)


func _read(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = binding
	uniform.add_id(_sampler)
	uniform.add_id(texture)
	return uniform


func _write(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform


func _run(step: int, size: Vector2i, uniforms: Array[RDUniform], settings := PackedByteArray()) -> void:
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipelines[step])
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shaders[step], 0, uniforms), 0)
	if not settings.is_empty():
		_rd.compute_list_set_push_constant(list, settings, settings.size())
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()
