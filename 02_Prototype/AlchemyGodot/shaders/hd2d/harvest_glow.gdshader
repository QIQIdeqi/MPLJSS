shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never;

uniform float strength = 0.0;

void fragment() {
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	ALBEDO = vec3(1.0, 0.40, 0.077);
	ALPHA = pow(facing, 8.0) * strength;
}
