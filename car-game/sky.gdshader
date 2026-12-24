shader_type sky;
// A photographed sky. The sun itself is a separate light, so its glare is capped here.

uniform sampler2D photo : filter_linear, repeat_enable, hint_default_black;
uniform float energy = 1.0;

void sky() {
	vec3 colour = texture(photo, SKY_COORDS).rgb;
	float cap = AT_CUBEMAP_PASS ? 12.0 : 60.0;
	float peak = max(colour.r, max(colour.g, colour.b));
	colour *= min(1.0, cap / max(peak, 0.001));
	if (EYEDIR.y < 0.0) {
		// Below the horizon there is ground, which matters for reflections and bounce light.
		colour = mix(colour, vec3(0.1, 0.1, 0.075), smoothstep(0.0, 0.08, -EYEDIR.y));
	}
	COLOR = colour * energy;
}
