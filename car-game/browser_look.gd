extends RefCounted

const SUN_ENERGY := 1.5
const SUN_COLOUR := Color(1.0, 0.89, 0.75)
const FOG_COLOUR := Color(0.35, 0.41, 0.56)
const FOG_AERIAL := 0.2
const CONTRAST := 1.03


static func active() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func apply(environment: Environment, sun: DirectionalLight3D) -> void:
	sun.light_energy = SUN_ENERGY
	sun.light_color = SUN_COLOUR
	environment.fog_light_color = FOG_COLOUR
	environment.fog_aerial_perspective = FOG_AERIAL
	environment.adjustment_contrast = CONTRAST
	environment.ssil_enabled = false
