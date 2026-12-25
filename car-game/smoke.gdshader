shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;

#include "res://colour_space.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(0.8);
varying vec2 facing;
varying vec3 seed;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = INSTANCE_CUSTOM.x;
	facing = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(facing * size, 0.0);
	facing *= 2.0;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float id = float(INSTANCE_ID);
	seed = vec3(fract(id * 0.618), fract(id * 0.381), INSTANCE_CUSTOM.y);
}

void fragment() {
	vec2 p = UV - 0.5;
	float lumps = texture(noise, p * 0.45 + seed.xy + vec2(0.0, seed.z * 0.06)).r;
	float wisps = texture(noise, p * 1.3 + seed.yx - vec2(seed.z * 0.1, 0.0)).r;
	float body = 1.0 - length(p) * 2.0;
	float density = smoothstep(0.0, 0.75, body * 1.5 + (lumps - 0.5) * 1.3 + (wisps - 0.5) * 0.7 - 0.12);
	density *= smoothstep(0.0, 0.25, body);

	float raw = texture(depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	raw = raw * 2.0 - 1.0;
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	density *= clamp(gap / 0.35, 0.0, 1.0) * smoothstep(0.8, 2.8, -VERTEX.z);

	vec2 bulge = facing * 0.8 + (vec2(lumps, wisps) - 0.5) * 1.2;
	NORMAL = normalize(vec3(bulge, 0.7));
	ALBEDO = to_output(to_light(tint) * mix(0.8, 1.0, lumps));
	BACKLIGHT = to_output(to_light(tint) * 0.25);
	ROUGHNESS = 1.0;
	ALPHA = density * COLOR.a;
}
