shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled;

// Same moving UV window as the planar effects capture. World XZ only affects
// placement; the streamed terrain mesh already supplies actual vertex height.
uniform sampler2D effects : source_color, filter_linear, repeat_disable;
uniform vec2 focus_xz;
uniform vec2 span;
varying vec2 ink_uv;

void vertex() {
	ink_uv = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - focus_xz) / span + vec2(0.5);
}

void fragment() {
	if (any(lessThan(ink_uv, vec2(0.0))) || any(greaterThan(ink_uv, vec2(1.0)))) {
		discard;
	}
	vec4 ink = texture(effects, ink_uv);
	ALBEDO = ink.rgb;
	ALPHA = ink.a;
}
