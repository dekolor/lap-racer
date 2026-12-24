shader_type spatial;

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_arm : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;
varying vec3 world_normal;
varying float woods;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	woods = COLOR.r;
	UV = world.xz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

void fragment() {
	vec2 p = world.xz;
	float large = texture(noise, p * 0.0043).r;
	float medium = texture(noise, p * 0.031).r;
	vec3 turf = texture(turf_colour, p * 0.37).rgb;
	turf = mix(turf, texture(turf_colour, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.09).rgb, 0.4);
	float value = dot(turf, vec3(0.35, 0.6, 0.05));
	// The scan is mostly bare soil; grade it towards mown grass, keeping some earth showing.
	vec3 lush = value * vec3(0.95, 1.45, 0.36);
	vec3 dry = value * vec3(1.65, 1.6, 0.62);
	vec3 colour = mix(lush, dry, smoothstep(0.38, 0.72, large * 0.6 + medium * 0.4));
	colour = mix(colour, turf * 1.2, 0.25) * 1.25;
	colour = mix(colour, vec3(0.028, 0.036, 0.013) * (0.6 + 0.8 * medium), woods * 0.85);
	float slope = 1.0 - normalize(world_normal).y;
	colour = mix(colour, vec3(0.13, 0.115, 0.095) * (0.6 + 0.8 * medium), smoothstep(0.26, 0.46, slope));
	ALBEDO = colour;
	vec3 arm = texture(turf_arm, p * 0.37).rgb;
	AO = arm.r;
	ROUGHNESS = arm.g;
	SPECULAR = 0.2;
	NORMAL_MAP = texture(turf_normal, p * 0.37).rgb;
	NORMAL_MAP_DEPTH = 1.0 - smoothstep(20.0, 120.0, length(VERTEX));
}
