shader_type spatial;
render_mode cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint = vec3(1.0);
uniform float sway = 0.006;
uniform float flutter = 0.004;
uniform float see_through = 0.6;
varying float shade;
varying vec3 vary;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float pick = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5);
	vary = mix(vec3(0.88, 1.0, 0.85), vec3(1.15, 1.08, 0.9), pick);
	shade = mix(0.42, 1.0, COLOR.r);
	float bend = VERTEX.y * sway;
	VERTEX.x += bend * sin(TIME * 1.4 + root.x * 0.7 + root.z * 0.4);
	VERTEX.z += bend * 0.6 * sin(TIME * 1.9 + root.z);
	VERTEX += flutter * sin(TIME * 5.0 + VERTEX.yzx * 9.0);
}

void fragment() {
	vec4 texel = texture(colour, UV);
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	vec3 leaf = to_light(texel.rgb) * tint * vary * shade;
	ALBEDO = to_output(leaf);
	BACKLIGHT = to_output(leaf * see_through);
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	AO = shade;
	AO_LIGHT_AFFECT = 0.3;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}