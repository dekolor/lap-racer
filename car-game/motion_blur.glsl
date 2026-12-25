#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 0) uniform sampler2D picture;
layout(set = 0, binding = 1) uniform sampler2D movement;
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image2D colour;

const int SAMPLES = 14;

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = textureSize(picture, 0);
	if (any(greaterThanEqual(pixel, size))) {
		return;
	}
	vec4 here = texelFetch(picture, pixel, 0);
	vec2 moved = texelFetch(movement, pixel, 0).rg;
	vec3 result = here.rgb;
	if (here.a > 0.5 && length(moved * vec2(size)) > 0.75) {
		vec2 uv = (vec2(pixel) + 0.5) / vec2(size);
		float jitter = fract(52.9829189 * fract(dot(vec2(pixel), vec2(0.06711056, 0.00583715))));
		vec4 sum = vec4(here.rgb, 1.0) * 0.5;
		for (int i = 0; i < SAMPLES; i++) {
			float along = (float(i) + jitter) / float(SAMPLES) - 0.5;
			vec4 tap = textureLod(picture, uv + moved * along, 0.0);
			sum += vec4(tap.rgb * tap.a, tap.a);
		}
		result = sum.rgb / sum.a;
	}
	imageStore(colour, pixel, vec4(result, 1.0));
}
