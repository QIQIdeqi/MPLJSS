shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;

uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
instance uniform float snow_retention : hint_range(0.0, 1.0) = 0.56;
varying vec3 world_position;
varying float up_facing;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_facing = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec2 cell = floor(world_position.xz * 40.8);
	float grain = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float patch = sin(world_position.x * 2.65 + world_position.z * 1.37)
		* cos(world_position.z * 3.06 - world_position.x * 1.13);
	float spread = smoothstep(0.06, 0.62, snow_cover + grain * 0.26 + patch * 0.14 - 0.18);
	ALBEDO = mix(vec3(0.69, 0.79, 0.87), vec3(0.91, 0.95, 0.98), grain);
	ROUGHNESS = 0.78;
	ALPHA = min(snow_cover * 1.5, 1.0) * spread * smoothstep(0.52, 0.93, up_facing) * COLOR.a * snow_retention;
}
