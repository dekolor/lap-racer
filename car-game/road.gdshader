shader_type spatial;
render_mode cull_disabled;
// UV is in metres: x across the road from the centre line, y along the lap.

uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 6.5;

float band_at(float value, float centre, float width, float blur) {
	float edge = blur + 0.006;
	return 1.0 - smoothstep(width - edge, width + edge, abs(value - centre));
}

float band(float value, float centre, float width) {
	return band_at(value, centre, width, fwidth(value));
}

void fragment() {
	vec2 p = UV;
	vec2 blur = fwidth(p);
	float large = texture(noise, p * 0.017).r;
	float medium = texture(noise, p * 0.11).r;
	float fine = texture(noise, p * 0.9).r;
	vec2 near_uv = p * 0.42;
	vec3 stone = texture(asphalt_colour, near_uv).rgb;
	// A second, turned and larger copy hides the repeat.
	vec3 stone_wide = texture(asphalt_colour, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.13).rgb;
	stone = mix(stone, stone_wide, 0.35);
	stone = mix(vec3(dot(stone, vec3(0.3, 0.6, 0.1))), stone, 0.35) * vec3(0.96, 1.0, 1.06);
	vec3 asphalt = stone * mix(2.3, 3.9, large * 0.7 + medium * 0.3);

	// Rubber laid down on a wandering racing line, in several overlapping tyre tracks.
	float line_x = 2.3 * sin(p.y * 0.0322) + 0.8 * sin(p.y * 0.0858);
	float rubber = 0.0;
	for (float i = -2.0; i < 3.0; i += 1.0) {
		float drift = line_x + i * 0.75 + 0.35 * sin(p.y * 0.05 + i * 2.1);
		rubber += exp(-pow((p.x - drift) / 0.28, 2.0)) * (0.35 + 0.65 * texture(noise, vec2(i * 0.17, p.y * 0.006)).r);
	}
	rubber = clamp(rubber, 0.0, 1.0);
	asphalt *= 1.0 - 0.5 * rubber;
	asphalt *= 1.0 - 0.45 * band(p.x, 0.32, 0.012) * step(0.4, medium);
	float edge_dust = smoothstep(half_width - 1.4, half_width, abs(p.x) + 0.7 * (medium - 0.5));
	asphalt = mix(asphalt, vec3(0.1, 0.085, 0.06), 0.45 * edge_dust);

	float worn = smoothstep(0.3, 0.62, fine * 0.5 + medium * 0.5 + dot(stone, vec3(2.0)));
	float paint = band(abs(p.x), half_width - 0.3, 0.07);
	vec3 paint_colour = vec3(0.62, 0.61, 0.57);
	if (p.y < 1.2) {
		float square = mod(floor(p.x / 0.4 + 100.0) + floor(p.y / 0.4), 2.0);
		paint = 1.0;
		paint_colour = mix(vec3(0.025), vec3(0.62), square);
	}
	// Grid slots behind the line.
	float back = 586.0 - p.y;
	if (back > 2.0 && back < 50.0) {
		float slot = mod(back - 2.0, 8.0);
		float side = mod(floor((back - 2.0) / 8.0), 2.0) < 0.5 ? 1.0 : -1.0;
		float across = p.x * side - 2.6;
		paint = max(paint, band_at(slot, 0.3, 0.06, blur.y) * step(abs(across), 1.25));
		paint = max(paint, band_at(abs(across), 1.2, 0.05, blur.x) * step(slot, 1.6));
	}
	paint *= mix(0.45, 0.95, worn) * (1.0 - 0.4 * rubber);
	paint_colour *= 0.65 + 0.5 * dot(stone, vec3(6.0));

	vec3 arm = texture(asphalt_arm, near_uv).rgb;
	ALBEDO = mix(asphalt, min(paint_colour, vec3(0.75)), paint);
	ROUGHNESS = clamp(mix(arm.g * 0.95 + 0.12 - 0.2 * rubber, 0.55, paint), 0.3, 1.0);
	SPECULAR = 0.45;
	AO = arm.r;
	NORMAL_MAP = texture(asphalt_normal, near_uv).rgb;
	NORMAL_MAP_DEPTH = 0.9 - 0.4 * paint;
}
