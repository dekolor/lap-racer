shader_type spatial;
render_mode cull_disabled;
// Fine blades that fill the gaps between the scanned tufts, coloured by the turf beneath them.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 tint;
varying float height;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	height = UV.y;
	float patch_noise = textureLod(noise, root.xz * 0.031, 0.0).r;
	float large = textureLod(noise, root.xz * 0.0043, 0.0).r;
	tint = mix(vec3(0.055, 0.092, 0.02), vec3(0.125, 0.12, 0.046), smoothstep(0.38, 0.72, large * 0.6 + patch_noise * 0.4));
	VERTEX *= 1.0 - smoothstep(40.0, 72.0, distance(root, CAMERA_POSITION_WORLD));
	VERTEX.y *= 0.4 + 0.5 * patch_noise;
	float gust = textureLod(noise, root.xz * 0.013 + TIME * vec2(0.045, 0.03), 0.0).r - 0.4;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world.xz += gust * 0.5 * height * height * VERTEX.y * 2.0;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	// Lit as if part of the ground, so blades blend into the field.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = tint * mix(0.4, 1.2, height);
	BACKLIGHT = tint * height * 0.6;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
