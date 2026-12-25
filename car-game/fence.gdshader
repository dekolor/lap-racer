shader_type spatial;
render_mode cull_disabled, shadows_disabled;

#include "res://colour_space.gdshaderinc"

uniform float cell = 0.075;
uniform float wire = 0.03;

float covered(float value) {
	float blur = fwidth(value);
	float away = abs(fract(value) - 0.5);
	float sharp = smoothstep(0.5 - wire - blur, 0.5 - wire + blur, away);
	return mix(sharp, wire * 2.0, smoothstep(0.3, 0.8, blur));
}

void fragment() {
	vec2 diamond = vec2(UV.x + UV.y, UV.x - UV.y) / cell;
	ALBEDO = to_output(vec3(0.3, 0.31, 0.32));
	METALLIC = 0.4;
	ROUGHNESS = 0.5;
	ALPHA = 1.0 - (1.0 - covered(diamond.x)) * (1.0 - covered(diamond.y));
}
