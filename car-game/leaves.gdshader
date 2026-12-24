shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D leaf : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 colour_a : source_color = vec3(0.4, 0.55, 0.2);
uniform vec3 colour_b : source_color = vec3(0.72, 0.62, 0.25);
varying vec3 tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float pick = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5);
	tint = mix(colour_a, colour_b, pick * pick) * (0.6 + 0.55 * COLOR.r);
	float sway = sin(TIME * 1.3 + root.x + VERTEX.y * 0.6) * 0.012 * VERTEX.y;
	VERTEX.x += sway + 0.03 * sin(TIME * 4.0 + VERTEX.z * 5.0 + VERTEX.y * 3.0);
}

void fragment() {
	vec4 texel = texture(leaf, UV);
	ALBEDO = tint * texel.rgb;
	// Smaller mip levels average the gaps away, so boost them to keep distant trees full.
	ALPHA = min(texel.a * (1.0 + 0.45 * textureQueryLod(leaf, UV).x), 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	BACKLIGHT = tint * 0.55;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
}
