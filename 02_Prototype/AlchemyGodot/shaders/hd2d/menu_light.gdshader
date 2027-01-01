shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/workshop_seals.gdshaderinc"

// A cool left leaf keeps the wordmark independent from sky and window values.
// The bottom and right remain open so dusk and foreground herbs read through.
void fragment() {
	vec2 p = UV;
	float edge = length((p - vec2(.55, .43)) * vec2(1.18, 1.11));
	float vignette = smoothstep(.42,.78,edge) * .45;
	float fade = 1.0 - smoothstep(.15,.72, p.x + .026 * (1.0 - p.y));
	float weight = max(vignette, fade * (.85 + .12 * p.y));
	vec3 shade = mix(vec3(.058,.045,.082), vec3(.106,.078,.112),
			exp(-14.0 * dot(p-vec2(.1,.27),p-vec2(.1,.27))));
	// Soft light peeking over the tree canopy. Animated at the same pace as
	// the tiny camera move, with no motion on the logotype or the text.
	vec2 delta = (p - vec2(.461 + .008 * sin(TIME * .13), -.074)) * vec2(1.76,1.0);
	float shaft = atan(delta.y, delta.x) + .026 * sin(TIME * .13);
	float ribs = .66 + .21 * sin(shaft * 12.6 + 1.4 * sin(shaft * 8.4)) + .12 * sin(shaft * 30.1);
	float glint = (1.0 - smoothstep(.0,.62,length(delta))) * ribs * .16;
	shade = workshop_seals(shade, SCREEN_UV, SCREEN_PIXEL_SIZE);
	COLOR = vec4(mix(shade, vec3(1.0,.703,.32), glint / max(weight + glint,.0001)),
			min(weight + glint, .98));
}
