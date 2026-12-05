shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool palette_enabled = false;
uniform float palette_source_white = 0.92;
uniform vec4 palette_accent_rect = vec4(0.0);

// A single SDR print stock for the whole book: deep umber, ochre wash,
// straw paper, and ivory highlights. Exposure comes from the drawing.
vec3 parchment_palette(vec3 rgb, vec2 uv, float source_white, vec4 accent_rect) {
	float tone = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	float t = clamp((tone - 0.09) / (source_white - 0.09), 0.0, 1.0);
	float top = clamp((tone - source_white) / (1.0 - source_white), 0.0, 1.0);
	vec3 dark_ink = vec3(0.220, 0.151, 0.103);
	vec3 umber_wash = vec3(0.596, 0.451, 0.310);
	vec3 parchment = vec3(0.957, 0.882, 0.745);
	vec3 light_paper = vec3(0.985, 0.942, 0.858);
	vec3 graded = t < 0.48 ? mix(dark_ink, umber_wash, t / 0.48) :
		mix(umber_wash, parchment, (t - 0.48) / 0.52);
	graded = mix(graded, light_paper, top * 0.68);
	if (accent_rect.z > 0.0 && accent_rect.w > 0.0) {
		vec2 p = (uv - accent_rect.xy) / accent_rect.zw;
		vec2 margin = min(p, vec2(1.0) - p);
		float area = smoothstep(0.0, 0.04, min(margin.x, margin.y));
		float olive = rgb.g - dot(rgb.rb, vec2(0.62, 0.38));
		float accent = area * smoothstep(0.012, 0.039, olive);
		vec3 olive_ink = mix(vec3(0.20, 0.217, 0.144), vec3(0.68, 0.725, 0.515), t);
		graded = mix(graded, olive_ink, accent * 0.90);
	}
	return graded;
}

float brush_seed(vec2 p) {
	// Deterministic and anchored in image space, not time or window pixels.
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float region_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 ease = f * f * (3.0 - 2.0 * f);
	return mix(mix(brush_seed(cell), brush_seed(cell + vec2(1.0, 0.0)), ease.x),
		mix(brush_seed(cell + vec2(0.0, 1.0)), brush_seed(cell + vec2(1.0)), ease.x), ease.y);
}

float ink_luma(vec3 rgb) {
	return dot(rgb, vec3(0.2126, 0.7152, 0.0722));
}

float alpha_weighted_luma(vec4 c) {
	// Transparent pixels are not ink, even if their hidden RGB channels are dark.
	return mix(1.0, ink_luma(c.rgb), c.a);
}

vec4 apply_ink(vec4 source, vec2 uv, float near_gray) {
	float gray = ink_luma(source.rgb);
	// Dark structures and real local dark edges reach the paper first.
	float darkness = 1.0 - gray;
	float edge = smoothstep(0.017, 0.145, max(0.0, near_gray - gray));
	float contour = max(edge * 0.83, smoothstep(0.34, 0.76, darkness));
	float shade = smoothstep(0.20, 0.53, darkness) * (1.0 - contour * 0.32);

	// Patches seed in different places. A small brush travels along the tilted
	// hatches within each patch; one or two passes start independently.
	vec2 p = uv * vec2(1.7777778, 1.0);
	float group = region_noise(p * 4.75 + vec2(0.67, 2.1));
	float local = region_noise(p * 12.0 + vec2(4.9, 1.7));
	float fine = region_noise(p * 56.0 + vec2(0.6, 3.2));
	float grain = region_noise(p * 205.0 + vec2(14.1, 7.0));
	vec2 stroke = vec2(dot(p, vec2(0.85, -0.53)), dot(p, vec2(0.53, 0.85)));
	float nib = fract(stroke.x * 20.0 + floor(stroke.y * 103.0) * 0.619);
	float hatch_a = smoothstep(0.13, 0.72, fract(stroke.y * 112.0 + fine * 0.29));
	float hatch_b = smoothstep(0.24, 0.69, fract((p.x - p.y * 0.41) * 108.0 + fine * 0.36));
	float time_base = 0.055 + 0.235 * group + 0.145 * local;
	float line_time = time_base + nib * 0.09 + fine * 0.07;
	float shaded_time = time_base + 0.18 + fine * 0.11 + grain * 0.07;
	float line = contour * smoothstep(line_time, line_time + 0.105, progress);
	float first_pass = hatch_a * smoothstep(shaded_time, shaded_time + 0.115, progress);
	float second_pass = hatch_b * smoothstep(shaded_time + 0.12, shaded_time + 0.27, progress);
	float hatch = shade * max(first_pass * 0.73, second_pass * 0.78);
	// The remaining fine marks and original colour settle last, staggered by
	// the same patches. In hold/exit Godot renders the untouched texture.
	float fill_start = 0.49 + group * 0.17 + local * 0.115 + fine * 0.065;
	float fill = smoothstep(fill_start, min(fill_start + 0.165, 0.999), progress);
	float ink = max(line, hatch);

	return vec4(source.rgb, source.a * mix(ink, 1.0, fill));
}


void fragment() {
	vec4 source = COLOR;
	vec4 revealed = source;
	if (progress < 1.0) {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * 2.0;
		float near_gray = 0.25 * (
			alpha_weighted_luma(texture(TEXTURE, clamp(UV + vec2(step_uv.x, 0.0), vec2(0.0), vec2(1.0)))) +
			alpha_weighted_luma(texture(TEXTURE, clamp(UV - vec2(step_uv.x, 0.0), vec2(0.0), vec2(1.0)))) +
			alpha_weighted_luma(texture(TEXTURE, clamp(UV + vec2(0.0, step_uv.y), vec2(0.0), vec2(1.0)))) +
			alpha_weighted_luma(texture(TEXTURE, clamp(UV - vec2(0.0, step_uv.y), vec2(0.0), vec2(1.0)))));
		revealed = apply_ink(source, UV, near_gray);
	}
	if (palette_enabled) {
		revealed.rgb = parchment_palette(revealed.rgb, UV, palette_source_white, palette_accent_rect);
	}
	COLOR = revealed;
}
