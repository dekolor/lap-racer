shader_type spatial;
render_mode cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(3.0);
uniform float scale = 0.42;
uniform float grey = 0.7;
uniform float bumps = 0.8;
uniform float raked = 0.0;

void fragment() {
	float large = texture(noise, UV * 0.021).r;
	float medium = texture(noise, UV * 0.13).r;
	vec3 stone = to_light(texture(ground_colour, UV * scale).rgb);
	stone = mix(stone, to_light(texture(ground_colour, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * UV * scale * 0.31).rgb), 0.3);
	stone = mix(stone, vec3(dot(stone, vec3(0.3, 0.6, 0.1))), grey);
	vec3 colour = stone * tint * (0.72 + 0.4 * large + 0.25 * medium);
	float furrow = UV.x * 3.4 + 2.5 * medium + 1.5 * large;
	float clear = raked * (1.0 - smoothstep(0.2, 0.6, fwidth(furrow)));
	ALBEDO = to_output(colour * (1.0 + 0.05 * sin(furrow * TAU) * clear));
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
	NORMAL_MAP = texture(ground_normal, UV * scale).rgb;
	NORMAL_MAP_DEPTH = bumps;
}
