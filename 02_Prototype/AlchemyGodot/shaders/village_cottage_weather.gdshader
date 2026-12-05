shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform bool snowflake = false;
uniform vec2 shelter_hull[6];
uniform int shelter_hull_size = 0;
uniform float shelter_amount : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	// Camera-facing quads; keep each CPU particle's random size.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	float coverage = 0.0;
	if (shelter_hull_size > 0) {
		vec2 p = SCREEN_UV * VIEWPORT_SIZE;
		float inset = 100000.0;
		for (int i = 0; i < shelter_hull_size; i++) {
			vec2 a = shelter_hull[i];
			vec2 edge = shelter_hull[(i + 1) % shelter_hull_size] - a;
			vec2 offset = p - a;
			inset = min(inset, (edge.x * offset.y - edge.y * offset.x) / max(length(edge), 0.001));
		}
		coverage = smoothstep(-2.0, 2.0, inset) * shelter_amount;
	}
	ALBEDO = snowflake ? vec3(0.93, 0.97, 1.0) : vec3(0.63, 0.79, 0.91);
	float opacity = snowflake ? 0.85 * max(0.0, 1.0 - length(UV - 0.5) * 2.0) : 0.44;
	ALPHA = opacity * (1.0 - coverage);
}
