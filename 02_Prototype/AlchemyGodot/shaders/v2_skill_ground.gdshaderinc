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

vec4 ground_effect(vec2 uv) {
	vec2 plane = uv * 2.0 - 1.0;
	vec2 pixels = floor(plane * 44.0);
	if (length(plane) > 1.0) { return vec4(0.0); }
	plane = (pixels + 0.5) / 44.0;
	float grain = noise_at(pixels);
	float r = length(plane);
	float angle = atan(plane.y, plane.x);
	float bank = 0.94 + 0.06 * sin(angle * 5.0 + sin(angle * 9.0) + age * 0.6);
	float border = 1.0 - smoothstep(bank - 0.13, bank, r);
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
	} else if (pattern == 6 || pattern == 7 || pattern == 8) {
		float front = 1.0 - smoothstep(0.04, 0.22, abs(r + 0.08 * sin(5.0 * angle + r * 3.0) - wave_radius));
		float detail;
		if (pattern == 6) {
			detail = smoothstep(0.50, 0.84, grain + 0.20 * sin(7.0 * angle + r * 13.0));
		} else if (pattern == 7) {
			detail = smoothstep(0.52, 0.94, cos(angle * 5.0 + r * 1.9)) * (0.44 + 0.56 * grain);
		} else {
			detail = smoothstep(0.38, 0.83, cos(r * 21.0 - age * 14.0 + 0.35 * sin(angle * 3.0)));
		}
		opacity = detail * (0.29 + 0.62 * front);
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
		opacity = max(weight, opacity);
	}
	return vec4(rgb + accent.rgb * glow * (0.78 + sin(age * 4.1 - angle * 3.0) * 0.22), opacity * strength * border);
}
