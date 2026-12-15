shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform bool snowflake = false;
uniform bool hd2d = false;
varying float visibility;
uniform vec2 shelter_hull[6];
uniform int shelter_hull_size = 0;
uniform vec2 shelter_extent = vec2(0.0);
uniform float shelter_amount : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	// Camera-facing quads; keep each CPU particle's random size.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
	visibility = 1.0;
	if (hd2d) {
		// Limit the projected size of a particle moving across the near plane.
		// Length and opacity taper before the particle reaches the camera.
		float distance_to_eye = -MODELVIEW_MATRIX[3].z;
		float height = (snowflake ? .05 : .17) * length(MODEL_MATRIX[1].xyz);
		float projected = 360.0 * PROJECTION_MATRIX[1].y * height / max(.05, distance_to_eye);
		float size_cap = snowflake ? 6.5 : 17.0;
		VERTEX.xy *= min(1., size_cap / max(.01, abs(projected)));
		visibility = smoothstep(.65, 2.6, distance_to_eye);
		if (!snowflake) {
			VERTEX.x -= .23 * VERTEX.y;
			VERTEX.x *= 1.12;
		}
	}
}

void fragment() {
	float coverage = 0.0;
	if (shelter_hull_size > 0) {
		vec2 p = SCREEN_UV * (shelter_extent.x > 0.0 ? shelter_extent : VIEWPORT_SIZE);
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
	if (hd2d) {
		if (snowflake) {
			vec2 d = abs(UV - .5);
			float crystal = max(d.x, d.y) + min(d.x, d.y) * .57;
			opacity = .78 * (1.0 - smoothstep(.18,.51,crystal));
		} else {
			opacity = .40 * smoothstep(.0,.63,UV.y) * (1.0 - smoothstep(.85,1.,UV.y));
		}
		opacity *= visibility;
	}
	ALPHA = opacity * (1.0 - coverage);
}
