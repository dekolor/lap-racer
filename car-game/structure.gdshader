shader_type spatial;

#include "res://colour_space.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 colour : source_color = vec3(0.6);
uniform float base_roughness = 0.6;
uniform float metal = 0.0;
uniform float ribs = 0.0;
uniform bool ribs_level = false;
uniform float dirt = 0.35;
varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 way = abs(facing);
	bool flat_top = way.y > 0.6;
	bool along_x = !flat_top && way.z > way.x;
	vec2 p = flat_top ? world.zx : (along_x ? world.xy : world.zy);
	float blotch = texture(noise, p * 0.19).r;
	float fine = texture(noise, p * 1.7 + 0.3).r;
	float streak = flat_top ? blotch : texture(noise, vec2(p.x * 0.8, p.y * 0.035)).r;
	float splash = flat_top ? 0.0 : exp(-max(world.y, 0.0) * 2.2);
	float grime = smoothstep(0.35, 0.8, streak * 0.6 + blotch * 0.25 + fine * 0.25) + splash * 0.7;
	vec3 paint = to_light(colour) * (0.86 + 0.28 * fine);
	paint = mix(paint, vec3(0.085, 0.075, 0.06), clamp(grime * dirt, 0.0, 0.8));
	if (ribs > 0.0) {
		float phase = (ribs_level ? p.y : p.x) * ribs;
		float clear = 1.0 - smoothstep(0.25, 0.7, fwidth(phase));
		float wave = sin(phase * TAU);
		vec3 across = ribs_level ? vec3(0.0, 1.0, 0.0) : along_x ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
		float tilt = clamp(cos(phase * TAU) * 1.8, -1.0, 1.0) * 0.55 * clear;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(across * tilt, 0.0)).xyz);
		paint *= mix(0.9, 0.82 + 0.18 * smoothstep(-0.8, 0.2, wave), clear);
	}
	ALBEDO = to_output(paint);
	METALLIC = metal * (1.0 - clamp(grime * dirt, 0.0, 1.0));
	ROUGHNESS = clamp(base_roughness + 0.25 * (fine - 0.45) + 0.3 * grime * dirt, 0.05, 1.0);
	SPECULAR = 0.4;
}
