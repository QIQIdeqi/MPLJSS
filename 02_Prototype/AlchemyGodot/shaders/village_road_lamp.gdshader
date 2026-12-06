shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://shaders/painted_scenery_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_disable;
uniform float snow_cover : hint_range(0.0, 1.0);
uniform float card_opacity : hint_range(0.0, 1.0) = 1.0;
uniform bool emits_glass = false;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec4 ink = texture(albedo_texture, UV);
	if (ink.a < 0.46) { discard; }
	if (card_opacity < 1.0) {
		const int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
		ivec2 pixel = ivec2(FRAGCOORD.xy) & ivec2(3);
		if ((float(bayer[pixel.x + 4 * pixel.y]) + 0.5) / 16.0 >= card_opacity) { discard; }
	}
	float upward = FRONT_FACING ? world_normal.y : -world_normal.y;
	// Only horizontal cap / footing facets collect snow. Never desaturate
	// the glass and framing using a uniform white coating.
	float frost = snow_cover * smoothstep(0.42, 0.78, upward) * 0.56;
	ALBEDO = mix(ink.rgb, vec3(0.63, 0.72, 0.77), frost);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (emits_glass) {
		// Limit emission to the gold panes, not the dark iron rails or caps.
		// The warm spectrum and hard energy bound keep panes from going white.
		float brightness = max(ink.r, ink.g);
		float pigment = smoothstep(0.07, 0.36, ink.r - ink.b);
		float pane = smoothstep(0.26, 0.66, brightness) * pigment;
		EMISSION = vec3(0.47, 0.16, 0.035) * pane;
	}
}

void light() {
	float incidence = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float wrap = max(0.0, incidence * 0.5 + 0.5);
		DIFFUSE_LIGHT += wrap * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += painted_local_light(LIGHT_COLOR, incidence, ATTENUATION, DIFFUSE_LIGHT)
			* (emits_glass ? 0.20 : 0.58);
	}
}
