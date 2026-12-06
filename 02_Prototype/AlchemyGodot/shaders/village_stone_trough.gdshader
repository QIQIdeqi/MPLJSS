shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_disable;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform float snow_slope_threshold : hint_range(0.0, 1.0) = 0.45;
// This material is private to one stone/liquid batch, not a shader instance slot.
uniform float card_opacity : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_point;
varying vec3 world_normal;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 ink = texture(albedo_texture, UV);
	if (ink.a < 0.46) { discard; }
	if (card_opacity < 0.999) {
		const int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
		ivec2 cell = ivec2(FRAGCOORD.xy) & ivec2(3);
		if ((float(bayer[cell.x + cell.y * 4]) + 0.5) / 16.0 >= card_opacity) { discard; }
	}
	float luma = dot(ink.rgb, vec3(0.30, 0.59, 0.11));
	vec2 snow_cell = floor(world_point.xz * 40.8);
	float grain = fract(sin(dot(snow_cell, vec2(12.9898, 78.233))) * 43758.5453);
	float slope = smoothstep(snow_slope_threshold, snow_slope_threshold + 0.13, world_normal.y);
	float cover = snow_cover * slope * smoothstep(0.22, 0.95, snow_cover + 0.36 * luma + 0.15 * grain);
	vec3 frost = mix(vec3(0.49, 0.61, 0.71), vec3(0.93, 0.97, 1.0), clamp(luma * 1.35 + 0.14 * grain, 0.0, 1.0));
	ALBEDO = mix(ink.rgb, frost, cover * (0.85 + 0.15 * grain));
	ROUGHNESS = snow_slope_threshold > 0.99 ? 0.60 : 0.94;
}

void light() {
	float incidence = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float soft = mix(1.0, ATTENUATION, 0.35);
		float brightness = mix(0.52, 1.0, (incidence * 0.5 + 0.5) * soft);
		vec3 tint = mix(vec3(0.96, 0.84, 0.70), vec3(1.0), brightness);
		DIFFUSE_LIGHT += brightness * tint * LIGHT_COLOR / PI;
	} else {
		float local_wrap = clamp((incidence + 0.15) / 1.15, 0.0, 1.0);
		DIFFUSE_LIGHT += local_wrap * ATTENUATION * LIGHT_COLOR / PI;
	}
}
