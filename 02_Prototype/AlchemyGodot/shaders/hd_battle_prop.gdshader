shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/painted_scenery_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_disable;
uniform float snow_cover : hint_range(0.0, 1.0);
uniform float card_opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 base = texture(albedo_texture, UV);
	if (base.a < 0.46) { discard; }
	// Depth-writing cutout; use the same ordered fade under Compatibility and Forward+.
	if (card_opacity < 1.0) {
		const int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
		ivec2 pixel = ivec2(FRAGCOORD.xy) & ivec2(3);
		if ((float(bayer[pixel.x + 4 * pixel.y]) + 0.5) / 16.0 >= card_opacity) { discard; }
	}

	// Keep the original oak/canopy snow mask and leave the trunk exposed.
	float mask = (1.0 - smoothstep(0.47, 0.69, UV.y))
		* smoothstep(-0.055, 0.045, base.g - base.r);
	float luma = dot(base.rgb, vec3(0.30, 0.59, 0.11));
	vec2 cell = floor(UV * 105.0);
	float grain = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float drift = 0.36 * luma + 0.15 * grain;
	float coverage = snow_cover * smoothstep(0.22, 0.95, snow_cover + drift) * mask;
	float relief = clamp(luma * 1.35 + grain * 0.14, 0.0, 1.0);
	vec3 frost = mix(vec3(0.49, 0.61, 0.71), vec3(0.93, 0.97, 1.0), relief);
	ALBEDO = mix(base.rgb, frost, coverage * (0.85 + 0.15 * relief));
	ROUGHNESS = 0.94;
	SPECULAR = 0.0;
}

void light() {
	float front_face = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += front_face * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += painted_local_light(LIGHT_COLOR, front_face, ATTENUATION, DIFFUSE_LIGHT);
	}
}
