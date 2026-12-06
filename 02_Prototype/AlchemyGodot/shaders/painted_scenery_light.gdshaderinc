// Painted pigment should be multiplied by light, not replaced by a white
// highlight. Skin, metal and fully modelled props may use other responses.
float painted_light_peak(vec3 light_value) {
	return max(light_value.r, max(light_value.g, light_value.b));
}

vec3 painted_local_light(vec3 light_color, float incidence, float attenuation, vec3 accumulated) {
	// Godot gives LIGHT_COLOR already scaled by PI. Keep hue, protect
	// contrast under overlapping warm lamps, and keep the falloff/shadow.
	vec3 energy = max(vec3(0.0), light_color / PI * incidence * attenuation);
	float headroom = clamp(1.15 - painted_light_peak(accumulated), 0.0, 0.46);
	return energy * (headroom / max(0.001, headroom + painted_light_peak(energy)));
}
