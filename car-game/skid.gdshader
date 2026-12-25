shader_type spatial;
render_mode depth_draw_never, cull_disabled;

#include "res://colour_space.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
uniform float clock_length = 128.0;
uniform float life = 45.0;
uniform int newest = 0;
uniform int most = 1600;
varying float strength;
varying float along;

void vertex() {
	strength = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, UV.y);
	along = INSTANCE_CUSTOM.w + UV.y * 0.4;
	float age = mod(now - INSTANCE_CUSTOM.z + clock_length, clock_length);
	strength *= 1.0 - smoothstep(life * 0.35, life, age);
	float behind = float((newest - INSTANCE_ID + most) % most) / float(most);
	strength *= 1.0 - smoothstep(0.8, 0.98, behind);
}

void fragment() {
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	float grain = texture(noise, vec2(UV.x * 0.05, along * 0.13)).r;
	float ribs = 0.86 + 0.14 * cos(UV.x * 25.0);
	ALBEDO = to_output(vec3(0.011, 0.011, 0.012));
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALPHA = clamp(strength * edge * ribs * mix(0.65, 1.15, grain), 0.0, 0.9);
}
