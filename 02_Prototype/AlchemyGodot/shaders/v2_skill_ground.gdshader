shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 accent : source_color = vec4(1.0);
uniform int pattern = 0;
uniform float age = 0.0;
uniform float strength = 1.0;
uniform float wave_radius = 0.7;
uniform sampler2D zone_atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 atlas_crop = vec4(0.0);
uniform int atlas_frame = 0;

float noise_at(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.55);
}

void fragment() {
	vec2 plane = UV * 2.0 - 1.0;
	vec2 pixels = floor(plane * 44.0);
	if (pattern != 5) {
		if (length(plane) > 1.0) { discard; }
		plane = (pixels + 0.5) / 44.0;
	}
	float grain = noise_at(pixels);
	float r = length(plane);
	float angle = atan(plane.y, plane.x);
	float border = 1.0 - smoothstep(0.74, 1.0, r);
	float core = 1.0 - smoothstep(0.0, 0.80, r);
	float opacity = 0.0;
	float glow = 0.0;
	vec3 rgb = tint.rgb;
	if (pattern == 0) {
		float splash = 1.0 - smoothstep(wave_radius * 0.45, wave_radius, r);
		float flecks = smoothstep(0.82, 0.99, grain) * splash;
		opacity = splash * 0.38 + flecks * 0.32;
		rgb = mix(tint.rgb, accent.rgb, flecks * 0.75);
		glow = flecks * 0.35;
	} else if (pattern == 2) {
		float lanes = smoothstep(0.33, 0.93, sin(angle * 3.0 - age * 2.4 + r * 13.0) + grain * 0.14);
		opacity = lanes * border * 0.42 + core * 0.39;
		rgb = mix(tint.rgb, accent.rgb, lanes * 0.63);
		glow = lanes * 0.24;
	} else if (pattern == 5) {
		float flow = sin(plane.x * 13.0 + plane.y * 7.0 + age * 1.8) * sin(plane.y * 11.0 - age * 2.0);
		float wet = smoothstep(-0.52, 0.62, flow + grain * 0.23);
		float pool = 1.0 - smoothstep(0.49, 0.99, r + (wet - 0.5) * 0.19);
		float bubbles = smoothstep(0.94, 0.99, grain) * (0.55 + 0.45 * cos(age * 3.4 + grain * 82.0));
		opacity = pool * (0.30 + wet * 0.36 + bubbles * 0.23);
		rgb = mix(tint.rgb, accent.rgb, wet * 0.28 + bubbles * 0.53);
		glow = bubbles * 0.21;
	} else if (pattern == 6 || pattern == 7 || pattern == 8) {
		float front = 1.0 - smoothstep(0.025, 0.115, abs(r - wave_radius));
		float detail;
		if (pattern == 6) {
			detail = smoothstep(0.50, 0.84, grain + 0.20 * sin(7.0 * angle + r * 13.0));
		} else if (pattern == 7) {
			detail = smoothstep(0.52, 0.94, cos(angle * 5.0 + r * 1.9)) * (0.44 + 0.56 * grain);
		} else {
			detail = smoothstep(0.38, 0.83, cos(r * 21.0 - age * 14.0 + 0.35 * sin(angle * 3.0)));
		}
		opacity = 0.20 + 0.45 * front + detail * 0.26;
		rgb = mix(tint.rgb, accent.rgb, 0.74 * front + 0.25 * detail);
		glow = 0.25 * front;
	} else {
		float flow = sin(plane.x * 10.0 + plane.y * 5.0 + age * 1.8) * sin(plane.y * 8.0 - plane.x * 4.0 - age);
		float patches = smoothstep(-0.35, 0.82, flow + grain * 0.18);
		opacity = core * 0.24 + patches * border * 0.43;
		rgb = mix(tint.rgb, accent.rgb, patches * 0.58);
		glow = patches * 0.15;
	}
	if (pattern == 2 || pattern == 4) {
		vec2 atlas_size = vec2(textureSize(zone_atlas, 0));
		vec2 tile_size = atlas_size / vec2(8.0, 3.0);
		vec2 tile = vec2(float(atlas_frame % 8), float(atlas_frame / 8));
		vec2 texel = floor(atlas_crop.xy + plane * atlas_crop.zw) + 0.5;
		vec4 art = texture(zone_atlas, (tile * tile_size + texel) / atlas_size);
		float weight = art.a * (pattern == 2 ? 0.88 : 0.62);
		rgb = mix(rgb, art.rgb, weight);
		opacity = max(weight, opacity * 0.84 + 0.13);
	}
	if (pattern != 5) {
		// The impact or zone is live across its full radius from the first frame.
		// A broken light lip and darker outer pixels keep that limit visible on grass.
		float lip = 1.0 - smoothstep(0.009, 0.030, abs(r - 0.966));
		float flecks = smoothstep(-0.36, 0.65, sin(angle * 8.0 + 0.65 * sin(angle * 11.0) - age));
		float edge = smoothstep(0.90, 0.99, r);
		rgb = mix(rgb, tint.rgb * 0.26, edge);
		rgb = mix(rgb, accent.rgb, lip * (0.35 + 0.63 * flecks));
		opacity = max(opacity * (0.72 + 0.28 * border), edge * 0.70 + 0.16 * lip);
		border = 1.0;
	}
	ALBEDO = rgb + accent.rgb * glow * (0.78 + sin(age * 4.1 - angle * 3.0) * 0.22);
	ALPHA = opacity * strength * border;
}
