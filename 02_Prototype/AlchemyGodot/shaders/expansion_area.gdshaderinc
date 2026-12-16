uniform sampler2D effect_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D wind_edge_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D healing_atlas : source_color, filter_nearest, repeat_disable;
uniform vec3 renewal_clock = vec3(0.0); // Seconds, fraction of the current heal interval, appearance.
uniform vec4 ink : source_color = vec4(1.0);
uniform int motif = 0; // Oil, mercury, frost, wind, renewal.
uniform int atlas_frame = 0;
uniform float opacity = 1.0;
uniform bool branch_palette = false;
uniform vec2 heading = vec2(1.0, 0.0);
uniform float half_angle = 0.61;
uniform float ring_inner = 0.9;
uniform float wake_width = 0.12;
uniform float oil_flash = -1.0;

vec2 frame_uv(vec2 uv, int frame) {
	vec2 tile = vec2(float(frame % 8), float(frame / 8));
	return (tile + clamp(uv, vec2(0.005), vec2(0.995))) / vec2(8.0, 3.0);
}

vec3 ice_wind_color(vec3 art) {
	if (!branch_palette) { return art; }
	float light = dot(art, vec3(0.22, 0.68, 0.10));
	return mix(ink.rgb * (0.24 + 0.80 * light), vec3(1.0), light * 0.47);
}

float frost_grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(41.23, 19.73))) * 874.81);
}

// Sample only the flat underside of the nova. One brief faceted wash
// marks the footprint. The ice block belongs to the victim, not the floor.
vec4 frost_print(vec2 p) {
	vec2 cell = floor(p * 45.0 + 0.5) / 45.0;
	float phase = float(atlas_frame) / 23.0;
	float reach = 0.32 + 0.68 * smoothstep(0.0, 0.30, phase);
	float r = length(cell);
	float mask = 1.0 - smoothstep(reach - 0.14, reach, r);
	vec2 facet = abs(cell);
	float cut = max(facet.y, facet.x * 0.866025 + facet.y * 0.5);
	float glass = step(0.51, cut) * 0.16 + step(0.72, cut) * 0.13;
	vec4 frost = texture(effect_atlas, frame_uv(vec2(0.5,0.85) + cell * vec2(0.33,0.036), 10));
	vec3 pigment = mix(ink.rgb * 0.67, ice_wind_color(frost.rgb), 0.44 + glass);
	return vec4(pigment, mask * opacity * (0.20 + glass + frost.a * 0.12));
}

vec4 wind_hook(vec2 uv, int frame) {
	if (any(lessThan(uv, vec2(0.01))) || any(greaterThan(uv, vec2(0.99)))) { return vec4(0.0); }
	vec4 cut = texture(wind_edge_atlas, frame_uv(uv, frame));
	// Offset the printed silhouette by three source pixels to give the pale cutting edge a dark bank.
	float bank = texture(wind_edge_atlas, frame_uv(uv - vec2(0.023, 0.024), frame)).a;
	float edge = smoothstep(0.12, 0.68, cut.a);
	float alpha = max(edge, smoothstep(0.09, 0.60, bank));
	float value = dot(cut.rgb, vec3(0.22, 0.68, 0.10));
	vec3 foam = mix(ink.rgb, vec3(1.0), 0.78);
	vec3 crest = mix(ink.rgb * 0.70, foam, smoothstep(0.35, 0.91, value));
	return vec4(mix(ink.rgb * 0.28, crest, edge), alpha);
}

vec4 wind_over(vec4 back, vec4 front) {
	float under = back.a * (1.0 - front.a);
	float alpha = front.a + under;
	return vec4((front.rgb * front.a + back.rgb * under) / max(0.001, alpha), alpha);
}

vec4 wind_print(vec2 p, vec2 pos, float distance_from_center) {
	if (dot(pos, heading) < distance_from_center * cos(half_angle)) { return vec4(0.0); }
	float along = dot(p, heading);
	float across = dot(p, vec2(-heading.y, heading.x));
	float phase = float(atlas_frame) / 23.0;
	float front = mix(0.42, 1.00, smoothstep(0.0, 0.56, phase));
	float width = max(0.028, max(along, 0.0) * tan(half_angle));
	float lane = across / width;
	// Keep the original breath's nozzle on the caster and open its banks to the gameplay angle.
	float stream = distance_from_center / front;
	vec2 source = vec2(12.0 + 164.0 * stream, 50.0 + 7.0 * stream * stream + lane * (3.0 + 35.0 * stream));
	vec4 gust = texture(effect_atlas, frame_uv(source / vec2(184.0, 104.0), atlas_frame));
	gust.a *= (1.0 - smoothstep(0.92, 1.03, stream)) * (1.0 - smoothstep(0.42, 1.0, phase) * 0.78) * 0.43;
	// The leading billow rolls forward, with two smaller counter-curls peeling off its wake.
	int cut_frame = min(1 + atlas_frame / 3, 7);
	vec4 crest = wind_hook(vec2(0.60 + (distance_from_center - front + 0.06) * 1.30, 0.55 + lane * 0.32), cut_frame);
	vec4 wake = wind_hook(vec2(0.55 + (along - front * 0.64) * 1.31, 0.57 - (lane + 0.19) * 0.55), cut_frame + 1);
	vec4 tail = wind_hook(vec2(0.55 + (along - front * 0.36) * 1.74, 0.53 + (lane - 0.20) * 0.85), cut_frame + 2);
	wake.a *= 0.90;
	tail.a *= 0.72;
	vec4 air = wind_over(wind_over(wind_over(gust, tail), wake), crest);
	float edge = (1.0 - smoothstep(0.92, 1.0, abs(lane))) * (1.0 - smoothstep(0.98, 1.0, distance_from_center));
	return vec4(ice_wind_color(air.rgb), air.a * opacity * edge);
}

// Mercury rolls over a dark undercut. Reflect PixelFX's whirlpool in short
// facets along the crest, with a broken wake on the already swept side.
vec4 mercury_print(vec2 pos, float radius) {
	float width = max(wake_width, 1.0 - ring_inner);
	if (radius < 1.0 - width) { return vec4(0.0); }
	float cell = min(0.046, 0.059 * wake_width);
	vec2 p = (floor(pos / cell) + 0.5) * cell;
	float along = atan(p.y,p.x + 0.00001);
	float age = float(atlas_frame) / 23.0;
	float ripple = sin(7.0 * along - age * 10.0 + 0.81 * sin(11.0 * along));
	float fold = sin(13.0 * along + age * 6.0);
	float depth = max(0.0,1.0 - length(p)) / (width * (0.69 + 0.19 * ripple + 0.086 * fold));
	if (depth > 1.36) { return vec4(0.0); }
	float spin = along - age * 1.24 + depth * 0.14;
	vec2 uv = vec2(0.5) + vec2(cos(spin)*0.44,sin(spin)*0.42) * (0.97 - 0.60 * depth);
	vec4 art = texture(effect_atlas,frame_uv(uv,atlas_frame));
	float streak = art.a * smoothstep(0.44,0.90,art.g);
	float roll = sin(5.0 * along + 5.0 * depth - age * 11.0 + ripple);
	float facet = smoothstep(0.42,0.92,roll) * (1.0 - smoothstep(0.35,0.90,depth));
	float rim = smoothstep(0.06,0.15,depth) * (1.0 - smoothstep(0.22,0.36,depth));
	float foam = smoothstep(0.36,0.56,depth) * (1.0 - smoothstep(0.70,1.0,depth));
	vec3 cold = mix(vec3(0.004,0.044,0.067),ink.rgb,0.18);
	vec3 body = mix(cold,ink.rgb * 1.24,smoothstep(0.09,0.39,depth));
	vec3 silver = mix(ink.rgb,vec3(0.86,1.0,1.0),0.82);
	float gleam = max(rim,max(streak * 0.84,facet * 0.89));
	gleam = max(gleam,foam * (0.44 + 0.24 * fold));
	// Break the highlight between crest and foam without darkening the silhouette.
	float reflection = smoothstep(0.28,0.39,depth) * (1.0 - smoothstep(0.43,0.55,depth));
	gleam *= 1.0 - reflection * (0.38 + 0.18 * fold);
	body = mix(body,ink.rgb,reflection);
	float alpha = 1.0 - smoothstep(0.58,1.0,depth);
	alpha = max(alpha,streak * (1.0 - smoothstep(0.72,1.36,depth)));
	return vec4(mix(body,silver,gleam), opacity * alpha);
}

// PixelFX rune-circle packs upright 3x5 glyphs onto a foreshortened ellipse.
// Place its three original marks back in local floor space before projection.
float renewal_letters(vec2 point, float spin) {
	float angle = atan(point.y, point.x + 0.00001) - spin;
	float slot = floor(angle * (12.0 / TAU) + 0.5);
	float symbol = mod(slot, 3.0);
	vec2 center = symbol < 1.0 ? vec2(102.5, 71.5) : (symbol < 2.0 ? vec2(92.5, 76.5) : vec2(74.5, 79.5));
	float rad = slot * (TAU / 12.0) + spin;
	vec2 outward = vec2(cos(rad), sin(rad));
	vec2 local = vec2(dot(point, vec2(-outward.y, outward.x)), 0.747 - dot(point, outward)) * 31.0;
	if (any(greaterThanEqual(abs(local), vec2(1.5, 2.5)))) { return 0.0; }
	vec4 letter = texture(effect_atlas, frame_uv((center + local) / vec2(128.0, 92.0), 0));
	return letter.a * smoothstep(0.56, 0.82, letter.r);
}

vec4 renewal_print(vec2 point) {
	float r = length(point);
	float spin = 0.4 * renewal_clock.x;
	float pulse = pow(abs(renewal_clock.y - 0.5) * 2.0, 2.0);
	vec2 turn = vec2(cos(spin), sin(spin));
	vec2 local = mat2(turn, vec2(-turn.y, turn.x)) * point;
	// Both atlases have their perspective baked in. Undo each squash on
	// the same unit disc. Only the actual game camera supplies perspective.
	vec2 rune_uv = (vec2(64.5, 71.0) + local * vec2(43.0, 12.9)) / vec2(128.0, 92.0);
	vec4 rune = texture(effect_atlas, frame_uv(rune_uv, 0));
	// Preserve the turning square and its inscribed circle without widening
	// vertical pixels when the 0.3-height source is unfolded.
	float circle = abs(r - 0.525);
	float square = abs(max(abs(local.x), abs(local.y)) - 0.371);
	float seal = (0.58 + 0.42 * rune.a) * (1.0 - smoothstep(0.003, 0.022, min(circle, square)));
	float letters = renewal_letters(point, spin);
	// The fully open holy/heal-aoe crest is frame 7 on the 6 by 4 sheet.
	// Sample only its edge, avoiding the rising crosses and pillar.
	vec2 crest_uv = (vec2(115.5, 81.5) + local * vec2(108.0, 21.6)) / vec2(230.0, 110.0);
	vec4 crest = texture(healing_atlas, (vec2(1.0) + crest_uv) / vec2(6.0, 4.0));
	float bank = 1.0 - smoothstep(0.007, 0.041, abs(r - 0.95));
	float rim = bank * (0.62 + 0.38 * crest.a);
	float glint = pow(abs(dot(point, vec2(cos(4.0 * spin), sin(4.0 * spin)))), 8.0);
	float trace = max(letters * 0.82, max(seal * 0.58, rim * (0.87 + glint)));
	vec3 pool = mix(ink.rgb * 0.18, ink.rgb * 0.68, r * r + 0.17 * pulse);
	vec3 silver = mix(ink.rgb, vec3(1.0, 0.96, 1.0), 0.55 + 0.31 * pulse);
	float strength = clamp(trace * (0.83 + 0.35 * pulse), 0.0, 1.0);
	float alpha = mix(0.33 + 0.06 * pulse, 0.97, strength);
	return vec4(mix(pool, silver, strength) + 0.25 * glint * ink.rgb, alpha * renewal_clock.z * (1.0 - smoothstep(0.95, 1.0, r)));
}

vec4 ground_ink(vec2 uv) {
	vec2 pos = uv * 2.0 - 1.0;
	float distance_from_center = length(pos);
	if (distance_from_center > 1.0) { return vec4(0.0); }
	if (motif == 1) { return mercury_print(pos,distance_from_center); }
	vec2 p = (floor(uv * 96.0) + 0.5) / 48.0 - 1.0;
	if (motif == 2) { return frost_print(p); }
	if (motif == 3) { return wind_print(p, pos, distance_from_center); }
	if (motif == 4) { return renewal_print(pos); }
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float fleck = sin(angle * 13.0 + sin(angle * 7.0));
	float bank = 0.93 + 0.065 * fleck;
	float fill = 0.37;
	vec2 sheet_uv = vec2(0.5);
	vec3 liquid = ink.rgb * 0.23;
	float frame_phase = float(atlas_frame) / 24.0;
	float sprite_mix = 1.0;
	if (motif == 0) {
		// Keep each sampled ember short; the atlas's whole flame bed stretches into stripes.
		vec2 tiles = mat2(vec2(0.91, 0.41), vec2(-0.41, 0.91)) * p * 3.45;
		tiles.x += 0.49 * mod(floor(tiles.y), 2.0);
		vec2 cell = floor(tiles);
		float seed = fract(sin(dot(cell, vec2(37.17, 14.91))) * 157.63);
		vec2 local = fract(tiles) - 0.5;
		local.x += 0.11 * sin(local.y * 5.0 + seed * 5.1 + frame_phase * 3.0);
		sheet_uv = vec2(0.28 + seed * 0.42 + local.x * 0.14, 0.64 + local.y * 0.16);
		float coal = 1.0 - smoothstep(0.44, 1.0, length(local * vec2(3.6, 5.0)));
		sprite_mix = coal * smoothstep(0.13, 0.49, seed);

		liquid = mix(vec3(0.031, 0.012, 0.007), ink.rgb * 0.085, 0.27 + seed * 0.28);
		fill = 0.60;
	}
	vec2 tile = vec2(float(atlas_frame % 8), float(atlas_frame / 8));
	vec4 art = texture(effect_atlas, (tile + clamp(sheet_uv, vec2(0.004), vec2(0.996))) / vec2(8.0, 3.0));
	if (motif == 0 && oil_flash >= 0.0) {
		// Uneven strips of the original hot oil travel through the footprint on a paid tick.
		float crest = mix(-0.90, 0.90, smoothstep(0.0, 0.91, oil_flash));
		float lane = p.x * 0.76 + p.y * 0.34 + sin(p.y * 8.0) * 0.11;
		float wave = 1.0 - smoothstep(0.05, 0.41, abs(lane - crest));
		float grain = frost_grain(floor(p * 16.0));
		float flame = art.a * (0.60 + sprite_mix * 0.40);
		float edge = 1.0 - smoothstep(bank - 0.14, bank, r);
		vec3 hot = mix(ink.rgb * 0.90, vec3(1.0, 0.83, 0.44), smoothstep(0.24, 0.89, art.r));
		return vec4(hot, wave * edge * opacity * max(flame, grain * 0.13));
	}
	if (motif == 0) { sprite_mix *= 0.51; }
	art.a *= sprite_mix;
	float light = dot(art.rgb, vec3(0.22, 0.68, 0.10));
	vec3 print_color = branch_palette ? ink.rgb * (0.28 + light) : art.rgb;
	vec3 color = mix(liquid, print_color, art.a);

	float alpha = max(fill, art.a * 0.84);
	alpha *= 1.0 - smoothstep(bank - 0.12, bank, r);
	return vec4(color, opacity * alpha);
}
