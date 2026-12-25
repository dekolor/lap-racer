extends RefCounted

const SUN_ENERGY := 1.5
const SUN_COLOUR := Color(1.0, 0.89, 0.75)
const FOG_COLOUR := Color(0.35, 0.41, 0.56)
const FOG_AERIAL := 0.2
const CONTRAST := 1.03
const FitSpeed := preload("res://fit_speed.gd")
const PIXELS := 900000.0
const SHADOW_REACH := 70.0

static var _light := -1


static func active() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func light() -> bool:
	if _light < 0:
		_light = int(OS.has_feature("web") and active() and bool(JavaScriptBridge.eval("Boolean(window.Phone && Phone.light)")))
	return _light == 1


static func lighten(main: Node3D) -> void:
	var view := main.get_viewport()
	var size := Vector2(main.get_window().size)
	main.resolution = FitSpeed.new(clampf(sqrt(PIXELS / maxf(size.x * size.y, 1.0)), 0.5, 1.0))
	view.scaling_3d_scale = main.resolution.scale
	view.msaa_3d = Viewport.MSAA_2X
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	var sun: DirectionalLight3D = main.get_node("Sun")
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = SHADOW_REACH
	var environment := (main.get_node("Environment") as WorldEnvironment).environment
	environment.ssao_enabled = false
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_256


static func apply(environment: Environment, sun: DirectionalLight3D) -> void:
	sun.light_energy = SUN_ENERGY
	sun.light_color = SUN_COLOUR
	environment.fog_light_color = FOG_COLOUR
	environment.fog_aerial_perspective = FOG_AERIAL
	environment.adjustment_contrast = CONTRAST
	environment.ssil_enabled = false
