shader_type spatial;
render_mode cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	float stripe_at = abs(fract(UV.y / 2.4) - 0.5) * 2.0;
	float edge = fwidth(UV.y / 2.4) + 0.004;
	float stripe = smoothstep(0.5 - edge, 0.5 + edge, stripe_at);
	float dirt = texture(noise, UV * vec2(0.5, 0.07)).r;
	float chips = dot(to_light(texture(asphalt_colour, UV * 0.7).rgb), vec3(4.0));
	vec3 colour = mix(vec3(0.42, 0.02, 0.016), vec3(0.6, 0.59, 0.55), stripe);
	colour *= 0.55 + 0.45 * dirt + 0.4 * chips;
	colour = mix(colour, vec3(0.05), smoothstep(0.55, 0.85, dirt + 0.6 * chips) * 0.7);
	ALBEDO = to_output(colour);
	ROUGHNESS = 0.62;
	SPECULAR = 0.4;
	NORMAL_MAP = texture(asphalt_normal, UV * 0.7).rgb;
	NORMAL_MAP_DEPTH = 0.6;
}
