shader_type spatial;
render_mode cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform vec3 colour : source_color = vec3(0.8);
uniform vec3 band : source_color = vec3(0.05, 0.1, 0.3);
varying float fold;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = UV.x * 7.0 - TIME * 6.0 + root.z;
	fold = cos(phase) * UV.x;
	VERTEX += NORMAL * sin(phase) * 0.16 * UV.x;
	VERTEX.y -= 0.22 * UV.x * UV.x;
}

void fragment() {
	vec3 cloth = mix(to_light(colour), to_light(band), step(0.36, UV.y) * step(UV.y, 0.64)) * (0.85 + 0.2 * fold);
	ALBEDO = to_output(cloth);
	BACKLIGHT = to_output(cloth * 0.4);
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
