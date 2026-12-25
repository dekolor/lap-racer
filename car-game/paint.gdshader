shader_type spatial;
render_mode cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform vec3 base : source_color = vec3(0.5, 0.01, 0.01);
uniform float metallic = 0.3;
uniform float roughness = 0.34;
uniform float lacquer = 1.0;
uniform float flakes = 1.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

float sparkle(vec3 p) {
	return fract(sin(dot(floor(p), vec3(12.99, 78.23, 37.72))) * 43758.5);
}

void fragment() {
	float bend = smoothstep(0.06, 0.25, length(fwidth(NORMAL)));
	float near = 1.0 - smoothstep(2.0, 7.0, length(VERTEX));
	float flake = (sparkle(local * 900.0) - 0.5) * flakes * near;
	ALBEDO = to_output(to_light(base) * (1.0 + 0.35 * flake));
	METALLIC = metallic * (1.0 - bend);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = to_output(to_light(base) * (0.75 + 0.12 * flake));
	ROUGHNESS = mix(mix(roughness, 0.1, lacquer), 0.9, bend);
	SPECULAR = mix(0.6, 0.05, bend);
#else
	ROUGHNESS = mix(roughness + 0.12 * flake, 0.9, bend);
	SPECULAR = mix(0.5, 0.05, bend);
#endif
	CLEARCOAT = lacquer * (1.0 - bend);
	CLEARCOAT_ROUGHNESS = 0.03;
}
