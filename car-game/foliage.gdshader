shader_type spatial;
render_mode cull_disabled;
// Scanned leaves, twigs and grass: moved by the wind and lit through from behind.

uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);
uniform float sway = 0.02;
uniform float flutter = 0.0;
uniform float see_through = 0.5;
uniform float upright = 0.0;
uniform float fade_from = 0.0;  // 0 keeps it at every distance
uniform bool shaded_inside = false;
varying float shade;
varying vec3 vary;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float pick = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5);
	vary = mix(vec3(1.05, 1.2, 0.95), vec3(1.35, 1.25, 1.0), pick);
	shade = shaded_inside ? mix(0.42, 1.0, COLOR.r) : 1.0;
	if (fade_from > 0.0) {
		VERTEX *= 1.0 - smoothstep(fade_from, fade_from * 1.35, distance(root, CAMERA_POSITION_WORLD));
	}
	float bend = VERTEX.y * sway;
	VERTEX.x += bend * sin(TIME * 1.4 + root.x * 0.7 + root.z * 0.4);
	VERTEX.z += bend * 0.6 * sin(TIME * 1.9 + root.z);
	VERTEX += flutter * sin(TIME * 5.0 + VERTEX.yzx * 9.0);
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), upright));
}

void fragment() {
	vec4 texel = texture(colour, UV);
	vec3 mapped = texture(arm, UV).rgb;
	ALBEDO = texel.rgb * tint * vary * shade;
	BACKLIGHT = ALBEDO * see_through;
	ROUGHNESS = max(mapped.g, 0.6);
	SPECULAR = mix(0.25, 0.06, upright);
	AO = shade;
	AO_LIGHT_AFFECT = 0.3;
	if (!FRONT_FACING && upright < 0.5) {
		NORMAL = mix(NORMAL, -NORMAL, 0.35);
	}
}
