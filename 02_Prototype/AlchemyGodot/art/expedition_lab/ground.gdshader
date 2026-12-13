shader_type spatial;
render_mode cull_disabled;
uniform sampler2D terrain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fringe : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 fringe_color : source_color = vec4(0.405, 0.45, 0.36, 1.0);
uniform float span = 3.0;
uniform float edge = 0.0;
uniform float desaturate = 0.12;
uniform bool water = false;
uniform int edge_axis = -1;
uniform bool stonework = false;
varying vec3 world_point;
void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = world_point.xz / span;
	vec3 broad = texture(terrain, uv).rgb;
	vec3 grain = texture(terrain, (uv + vec2(0.19, 0.37)) * 2.11).rgb;
	float variation = sin(world_point.x * 0.64 + sin(world_point.z * 0.27)) * cos(world_point.z * 0.76);
	vec3 raw = mix(broad, grain, 0.34);
	if (stonework) {
		vec3 weights = pow(abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), vec3(4.0));
		weights /= max(0.001, weights.x + weights.y + weights.z);
		raw = texture(terrain, world_point.zy / span).rgb * weights.x + broad * weights.y
		    + texture(terrain, world_point.xy / span).rgb * weights.z;
	}
	float luma = dot(raw, vec3(0.2126, 0.7152, 0.0722));
	vec3 base = mix(raw, vec3(luma), desaturate) * tint.rgb * (1.0 + 0.12 * variation);
	if (edge > 0.0) {
		vec2 d = min(UV, vec2(1.0) - UV);
		float n = 0.48 + 0.14 * sin(world_point.x * 12.2) + 0.14 * sin(world_point.z * 16.3)
		      + 0.1 * sin(world_point.x * 29.0 + world_point.z * 27.0);
		float distance_to_verge = edge_axis == 0 ? d.x : (edge_axis == 1 ? d.y : min(d.x, d.y));
		float alpha = smoothstep(edge * n * 0.48, edge * (n + 0.52), distance_to_verge);
		// Fade the final steps of a route into the neighboring room. Keep its
		// direction readable without printing a straight crossbar on the turf.
		if (edge_axis >= 0) {
			float end_distance = edge_axis == 0 ? d.y : d.x;
			alpha *= smoothstep(0.014 * n, 0.17 + 0.04 * n, end_distance);
		}
		vec3 verges = texture(fringe, world_point.xz / 3.0).rgb * fringe_color.rgb * (1.0 + 0.12 * variation);
		base = mix(verges, base, alpha);
	}
	ALBEDO = base;
	ROUGHNESS = 1.0;
	SPECULAR = 0.13;
	if (water) {
		float phase = uv.y * 25.0 + uv.x * 5.0 + sin(uv.x * 3.1 - TIME * 0.5) * 1.7;
		float fold = pow(0.5 + 0.5 * sin(phase - TIME * 0.78), 13.0);
		float gaps = smoothstep(0.18, 0.94, 0.5 + 0.5 * sin(uv.x * 12.0 + uv.y * 7.7 + TIME * 0.45));
		ALBEDO = tint.rgb * (0.65 + 0.45 * fold * gaps + 0.20 * broad.r);
		ROUGHNESS = 0.88;
	}
}
