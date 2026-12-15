shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix, shadows_disabled;
void fragment() {
	float r = length(2.0 * UV - 1.0);
	ALBEDO = vec3(.021, .012, .033);
	ALPHA = (1.0 - smoothstep(0.08, .96, r)) * .53;
}
