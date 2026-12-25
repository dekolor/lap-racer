shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_test_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;

uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform mat4 to_before;
uniform mat4 to_car;
uniform float exposure = 0.0;

const int SAMPLES = 10;
const float LONGEST = 0.034;
const vec3 CAR_CENTRE = vec3(0.0, 0.8, 0.0);
const vec3 CAR_HALF = vec3(1.2, 0.66, 2.5);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 point_at(vec2 uv, mat4 unproject) {
	float raw = textureLod(depth, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	raw = raw * 2.0 - 1.0;
#endif
	vec4 point = unproject * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return point.xyz / point.w;
}

float beside_car(vec3 point) {
	vec3 away = abs((to_car * vec4(point, 1.0)).xyz - CAR_CENTRE);
	return all(lessThan(away, CAR_HALF)) ? 0.0 : 1.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 here = textureLod(picture, uv, 0.0).rgb;
	vec3 point = point_at(uv, INV_PROJECTION_MATRIX);
	vec3 before = (to_before * vec4(point, 1.0)).xyz;
	vec3 result = here;
	if (beside_car(point) > 0.5 && before.z < -0.05) {
		vec4 spot = PROJECTION_MATRIX * vec4(before, 1.0);
		vec2 moved = (uv - (spot.xy / spot.w * 0.5 + 0.5)) * exposure;
		float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
		moved /= 1.0 + length(moved * vec2(1.0, 1.0 / aspect)) / LONGEST;
		if (length(moved * VIEWPORT_SIZE) > 0.75) {
			float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			vec4 sum = vec4(here, 1.0) * 0.5;
			for (int i = 0; i < SAMPLES; i++) {
				vec2 at = uv + moved * ((float(i) + jitter) / float(SAMPLES) - 0.5);
				float keep = beside_car(point_at(at, INV_PROJECTION_MATRIX));
				sum += vec4(textureLod(picture, at, 0.0).rgb, 1.0) * keep;
			}
			result = sum.rgb / sum.a;
		}
	}
	ALBEDO = result;
}
