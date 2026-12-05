shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D ground_ink : source_color, filter_linear, repeat_disable;

void fragment() {
	vec4 ink = texture(ground_ink, SCREEN_UV);
	if (ink.a <= 0.001) {
		discard;
	}
	// The transparent viewport stores pre-multiplied RGB; use straight alpha for this pass.
	ALBEDO = ink.rgb / ink.a;
	ALPHA = ink.a;
}
