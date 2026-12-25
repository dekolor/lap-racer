shader_type spatial;
render_mode cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D directions : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float hide_within = 0.0;
uniform float only_row = -1.0;
uniform vec2 tallness = vec2(1.0);
uniform vec3 tint = vec3(1.0);
varying vec3 vary;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float pick = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5);
	float cell = only_row < 0.0 ? floor(pick * 3.999) : only_row;
	float grow = length(MODEL_MATRIX[1].xyz);
	vary = mix(vec3(0.62, 0.8, 0.62), vec3(1.0, 0.98, 0.8), fract(pick * 7.3));
	float stretch = mix(tallness.x, tallness.y, fract(pick * 13.7));
	vec3 to_camera = CAMERA_POSITION_WORLD - root;
	vec3 ahead = normalize(vec3(to_camera.x, 0.0, to_camera.z));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), ahead));
	float flip = fract(pick * 31.7) < 0.5 ? 1.0 : -1.0;
	vec3 at = root + (side * VERTEX.x + vec3(0.0, VERTEX.y * stretch, 0.0)) * grow;
	if (length(to_camera) < hide_within) {
		at = root;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * ahead);
	TANGENT = normalize(inverse(mat3(MODEL_MATRIX)) * side);
	BINORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	UV = vec2(0.5 + (UV.x - 0.5) * flip, (UV.y + cell) / 4.0);
	UV2 = vec2(flip, 0.0);
}

void fragment() {
	vec4 texel = texture(colour, UV);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec2 texels = UV * vec2(textureSize(colour, 0));
	float level = max(0.5 * log2(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)))), 0.0);
#else
	float level = textureQueryLod(colour, UV).x;
#endif
	ALPHA = min(texel.a * (1.0 + 0.35 * level), 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	vec3 facing = to_light(texture(directions, UV).rgb) * 2.0 - 1.0;
	facing.x *= UV2.x;
	NORMAL = normalize(TANGENT * facing.x + BINORMAL * (facing.y + 0.35) + normalize(NORMAL) * max(facing.z, 0.2));
	vec3 leaf = to_light(texel.rgb) * tint * vary * 0.85;
	ALBEDO = to_output(leaf);
	BACKLIGHT = to_output(leaf * 0.4);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
