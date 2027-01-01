shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/workshop_seals.gdshaderinc"

// The room texture and local gradients already supply their own color and opacity.
uniform bool preserve_surface = false;

// The scene remains visible under this veil. All dialog content draws above it.
void fragment() {
	vec3 base = COLOR.rgb;
	float opacity = COLOR.a;
	if (!preserve_surface) {
		vec2 p = SCREEN_UV - vec2(0.5, 0.45);
		float edge = smoothstep(0.04, 0.56, dot(p, p));
		float light = 1.0 - smoothstep(0.0, 0.54, length(p + vec2(0.26, 0.17)));
		base = mix(vec3(0.078, 0.065, 0.10), vec3(0.042, 0.035, 0.060), edge);
		base += vec3(0.045, 0.022, 0.013) * light;
		opacity = clamp(opacity + edge * 0.09, 0.0, 1.0);
	}
	COLOR = vec4(workshop_seals(base, SCREEN_UV, SCREEN_PIXEL_SIZE), opacity);
}
