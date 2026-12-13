uniform sampler2D effect_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D wind_edge_atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 ink : source_color = vec4(1.0);
uniform int motif = 0; // Oil, mercury, frost, wind, renewal.
uniform int atlas_frame = 0;
uniform float opacity = 1.0;
uniform bool branch_palette = false;
uniform vec2 heading = vec2(1.0, 0.0);
uniform float half_angle = 0.61;
uniform float ring_inner = 0.9;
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

vec4 frost_print(vec2 p) {
	// Each patch samples a different fragment of the atlas's original crust and ice tufts.
	vec2 tiles = mat2(vec2(0.92, 0.39), vec2(-0.39, 0.92)) * p * 2.2;
	tiles.x += 0.46 * mod(floor(tiles.y), 2.0);
	float seed = frost_grain(floor(tiles));
	vec2 local = fract(tiles) - 0.5;
	vec2 patch_uv = vec2(0.16 + seed * 0.68 + local.x * 0.31, 0.78 + local.y * 0.68);
	vec4 patch = texture(effect_atlas, frame_uv(patch_uv, atlas_frame));
	float r = length(p);
	float phase = float(atlas_frame) / 23.0;
	float front = mix(0.25, 1.00, smoothstep(0.0, 0.40, phase));
	float spread = 1.0 - smoothstep(front - 0.14, front + 0.08, r);
	float edges = 1.0 - smoothstep(0.28, 0.50, max(abs(local.x), abs(local.y)));
	float grain = frost_grain(floor(p * 25.0));
	float powder = smoothstep(0.84, 0.99, grain) * (0.20 + 0.17 * spread);
	float crust = patch.a * edges * spread;
	float silhouette = 1.0 - smoothstep(0.87 + grain * 0.10, 1.00, r);
	vec3 bed = mix(ink.rgb * 0.31, ink.rgb, grain * 0.80);
	vec3 color = mix(bed, ice_wind_color(patch.rgb), crust);
	float alpha = (0.026 + max(powder, crust * 0.68)) * silhouette;
	return vec4(color, alpha * opacity);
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

vec4 ground_ink(vec2 uv) {
	vec2 pos = uv * 2.0 - 1.0;
	float distance_from_center = length(pos);
	if (distance_from_center > 1.0) { return vec4(0.0); }
	vec2 p = (floor(uv * 96.0) + 0.5) / 48.0 - 1.0;
	if (motif == 2) { return frost_print(p); }
	if (motif == 3) { return wind_print(p, pos, distance_from_center); }
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float fleck = sin(angle * 13.0 + sin(angle * 7.0));
	float bank = 0.93 + 0.065 * fleck;
	float fill = 0.37;
	vec2 sheet_uv = vec2(0.5);
	vec3 liquid = ink.rgb * 0.23;
	float frame_phase = float(atlas_frame) / 24.0;
	float sprite_mix = 1.0;
	float shine = 0.0;
	vec3 gleam = mix(ink.rgb, vec3(1.0), 0.38);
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
	} else if (motif == 1) {
		if (distance_from_center < ring_inner) { return vec4(0.0); }
		// The whirlpool's silver striations travel only on the advancing front.
		float wave = smoothstep(ring_inner, 1.0, r);
		sheet_uv = vec2(0.5) + vec2(cos(angle) * 0.42, sin(angle) * 0.39) * (0.30 + 0.68 * wave);
		float sweep = angle * 8.0 + 0.83 * sin(angle * 5.0) - frame_phase * 10.0;
		float beads = smoothstep(0.06, 0.93, sin(sweep + 2.0 * wave));
		shine = beads * (0.25 + 0.75 * sin(3.14159 * wave));
		liquid = ink.rgb * (0.17 + 0.25 * wave);
		gleam = mix(ink.rgb, vec3(1.0), 0.52) * 1.45;
		sprite_mix = 0.36 + 0.31 * beads;

		fill = 0.50 + wave * 0.26;
	} else {
		// The rune circle occupies the lower ellipse in its 128x92 frame.
		sheet_uv = vec2(0.5, 0.76) + p * vec2(0.38, 0.18);
		sprite_mix = 0.70 + 0.20 * cos(angle * 3.0 + frame_phase * 2.0);
		fill = 0.28;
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

	color = mix(color, gleam, shine);
	float alpha = max(max(fill, shine * 0.94), art.a * 0.84);
	if (motif != 1) { alpha *= 1.0 - smoothstep(bank - 0.12, bank, r); }
	return vec4(color, opacity * alpha);
}
