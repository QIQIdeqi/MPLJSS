shader_type canvas_item;
render_mode unshaded;

// Coordinates are local HUD pixels, with one extra pixel for the fine outline.
uniform vec2 track_size;
uniform bool boss;
uniform float life;
uniform float previous_life;
uniform float trail_alpha;
uniform float warning;

// Signed distance to a rectangle with clipped 45-degree corners.
float plate(vec2 point, vec2 size, float cut) {
	vec2 d = abs(point) - 0.5 * size;
	return max(max(d.x, d.y), (d.x + d.y + min(cut, size.x * 0.5)) * 0.70710678);
}

float coverage(vec2 point, float length, float cut) {
	if (length <= 0.0) {
		return 0.0;
	}
	vec2 box = vec2(length, 6.0);
	return clamp(0.5 - plate(point - vec2(length * 0.5, 0.0), box, cut), 0.0, 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * (track_size + 2.0);
	float edge = plate(p, track_size, boss ? 5.0 : 4.0);
	vec3 base = (boss ? vec3(23.,24.,21.) : vec3(24.,25.,19.)) / 255.;
	vec3 rim = (boss ? vec3(218.,179.,122.) : vec3(240.,217.,162.)) / 255.;
	float opacity = clamp(0.5 - edge, 0., 1.) * (boss ? 1. : 0.94118);
	float stroke = clamp(1. - abs(edge), 0., 1.);
	// Composite the hairline over the translucent well without dark fringes.
	float alpha = stroke + (1. - stroke) * opacity;
	vec3 ink = mix(base, rim, stroke / max(alpha, 0.0001));

	float span = track_size.x - (boss ? 6.0 : 4.0);
	vec2 q = p + vec2(span * 0.5, 0.0);
	float cut = boss ? 3.0 : 2.0;
	float width = min(span, max(life * span, life > 0.0 ? 1.0 : 0.0));
	if (boss) {
		width = round(width);
	}
	float filled = coverage(q, width, cut);
	float lost = coverage(q, previous_life * span, cut);
	vec3 fill;
	if (boss) {
		// The red-to-coral gradient stays anchored to the complete track.
		fill = mix(vec3(171.,68.,74.), vec3(225.,129.,104.), UV.x);
	} else {
		float y = clamp(0.5 + p.y / 6.0, 0., 1.);
		vec3 red = vec3(206.,76.,62.);
		fill = y < 0.5 ? mix(vec3(255.,172.,139.), red, y * 2.0)
		              : mix(red, vec3(170.,57.,44.), y * 2.0 - 1.0);
		fill = mix(fill, vec3(255.,85.,51.), warning * 0.38);
	}
	ink = mix(ink, vec3(0.85, 0.49, 0.34), lost * trail_alpha * 0.68);
	COLOR = vec4(mix(ink, fill / 255., filled), mix(alpha, 1., filled));
}
