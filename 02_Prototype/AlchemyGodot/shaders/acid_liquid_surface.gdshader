shader_type spatial;
render_mode unshaded, blend_mix, cull_back;

uniform vec4 tint : source_color = vec4(0.61, 0.81, 0.22, 1.0);
uniform float age = 0.0;
uniform float phase = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
varying vec2 patch_pos;

void vertex() {
	patch_pos = VERTEX.xz;
	float r = length(patch_pos);
	float a = atan(patch_pos.y, patch_pos.x + 0.00001) + phase;
	float lobes = 0.887 + 0.064 * sin(3.0 * a) + 0.034 * cos(5.0 * a) + 0.015 * sin(9.0 * a + 0.35 * sin(age));
	VERTEX.xz *= mix(1.0, lobes, r);
	VERTEX.y += 0.06 * sin(dot(patch_pos, vec2(4.0, -5.0)) + age * 2.2) * (1.0 - r);
}

// The crest breaks into arcs as it travels through the uneven film.
float ripple(vec2 delta, float cycle, float reach) {
	float d = length(delta) + 0.021 * sin(delta.x * 13.0 + delta.y * 6.0);
	float crest = 1.0 - smoothstep(0.006, 0.038, abs(d - (0.032 + reach * cycle)));
	float arc = smoothstep(-0.20, 0.50, sin(delta.x * 11.0 - delta.y * 7.0 + phase));
	return crest * arc * sin(3.14159 * cycle);
}

void fragment() {
	vec2 p = floor(patch_pos * 83.0 + 0.5) / 83.0;
	float r = length(p);
	float stream = sin(dot(p, vec2(6.4, 4.8)) + 1.3 * sin(p.y * 5.3 - age * 0.65) + age * 0.73 + phase);
	float deep = smoothstep(-0.75, 0.82, stream);
	float islands = sin(p.x * 9.4 - p.y * 6.1 + sin(p.y * 7.7) - age * 0.72 + phase);
	float flow = abs(stream + 0.28 * sin(p.x * 11.0 + p.y * 4.5 - age * 0.46));
	float fold = sin(p.x * 5.1 + p.y * 9.6 + 1.4 * stream - age * 0.68 + phase);
	float vein_width = mix(0.11, 0.22, 0.5 + 0.5 * fold);
	float veins = (1.0 - smoothstep(0.035, vein_width, flow)) * smoothstep(-0.42, 0.68, islands);
	float vein_halo = (1.0 - smoothstep(0.07, 0.44, flow)) * smoothstep(-0.62, 0.55, islands);
	float bank = r + 0.058 * sin(15.0 * p.x + sin(10.0 * p.y)) + 0.028 * cos(21.0 * p.y + phase);
	float wet_edge = 1.0 - smoothstep(0.93, 1.0, bank);
	float bank_dist = abs(bank - 0.86);
	float bank_light = smoothstep(-0.60, 0.50, islands + 0.30 * stream);
	float meniscus = (1.0 - smoothstep(0.008, 0.033, bank_dist)) * bank_light;
	float bank_halo = (1.0 - smoothstep(0.025, 0.105, bank_dist)) * bank_light;
	float waves = ripple(p - vec2(0.09, 0.03), fract(age * 1.25), 0.68);
	waves = max(waves, ripple(p - vec2(0.34, -0.29), fract(age * 0.93 + 0.27), 0.26));
	waves = max(waves, ripple(p - vec2(-0.42, 0.19), fract(age * 1.08 + 0.63), 0.22));

	vec3 hue = tint.rgb / max(0.001, max(tint.r, max(tint.g, tint.b)));
	vec3 ink = vec3(0.004, 0.009, 0.010) + 0.024 * hue * hue;
	vec3 hot = mix(sqrt(hue), vec3(1.0), 0.19);
	float inner_crest = max(veins * 0.84, waves);
	float crest = max(inner_crest, meniscus);
	float halo = max(vein_halo * 0.53, bank_halo);
	// Only a few crest tips catch a pale reflection between reactions.
	float reaction = max(1.0 - smoothstep(0.08, 0.35, age), smoothstep(0.0, 0.55, pulse));
	float tips = smoothstep(0.24, 0.90, fold);
	float specular_crest = max(meniscus, inner_crest * mix(0.31 + 0.61 * tips, 1.0, reaction));
	// In an unshaded material the visible color carries the HDR radiance.
	vec3 film = mix(ink, hue * 0.23, deep * deep);
	ALBEDO = film + hue * halo * (0.49 + pulse * 0.39)
		+ hue * inner_crest * (1.0 - reaction) * 0.54
		+ hot * specular_crest * specular_crest * (1.80 + pulse * 1.35);
	float film_alpha = mix(0.36, 0.68, max(deep, 0.70 * (1.0 - r)));
	ALPHA = strength * wet_edge * mix(film_alpha, 0.96, max(crest, 0.70 * halo));
}
