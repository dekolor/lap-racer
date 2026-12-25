#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 to_light(vec3 shown) {
	return mix(pow((shown + 0.055) / 1.055, vec3(2.4)), shown / 12.92, lessThan(shown, vec3(0.04045)));
}

vec3 to_output(vec3 light) {
	vec3 safe = max(light, vec3(0.0));
	return mix(1.055 * pow(safe, vec3(1.0 / 2.4)) - 0.055, safe * 12.92, lessThan(safe, vec3(0.0031308)));
}
#else
vec3 to_light(vec3 shown) {
	return shown;
}

vec3 to_output(vec3 light) {
	return light;
}
#endif
