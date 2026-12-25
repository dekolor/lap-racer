#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8) in;

layout(set = 0, binding = 0) uniform sampler2D colour;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(rgba16f, set = 0, binding = 2) uniform restrict writeonly image2D picture;
layout(rg16f, set = 0, binding = 3) uniform restrict writeonly image2D movement;

layout(push_constant, std430) uniform Params {
	vec4 to_before[3];
	vec4 to_car[3];
	float near;
	float far;
	float slope;
	float exposure;
} params;

const float LONGEST = 0.034;
const vec3 CAR_CENTRE = vec3(0.0, 0.8, 0.0);
const vec3 CAR_HALF = vec3(1.2, 0.66, 2.5);

vec3 transform(vec4 rows[3], vec3 point) {
	vec4 p = vec4(point, 1.0);
	return vec3(dot(rows[0], p), dot(rows[1], p), dot(rows[2], p));
}

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = textureSize(colour, 0);
	if (any(greaterThanEqual(pixel, size))) {
		return;
	}
	vec2 uv = (vec2(pixel) + 0.5) / vec2(size);
	float aspect = float(size.x) / float(size.y);
	vec2 lens = params.slope * vec2(aspect, 1.0);

	float raw = texelFetch(depth, pixel, 0).r;
	float away = params.near * params.far / (params.near + raw * (params.far - params.near));
	vec3 point = vec3(vec2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0) * lens, -1.0) * away;

	bool on_car = all(lessThan(abs(transform(params.to_car, point) - CAR_CENTRE), CAR_HALF));
	vec3 before = transform(params.to_before, point);
	vec2 moved = vec2(0.0);
	if (!on_car && before.z < -params.near) {
		vec2 spot = before.xy / -before.z / lens;
		moved = (uv - vec2(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5)) * params.exposure;
		float streak = length(moved * vec2(1.0, 1.0 / aspect));
		moved /= 1.0 + streak / LONGEST;
	}
	imageStore(picture, pixel, vec4(texelFetch(colour, pixel, 0).rgb, on_car ? 0.0 : 1.0));
	imageStore(movement, pixel, vec4(moved, 0.0, 0.0));
}
