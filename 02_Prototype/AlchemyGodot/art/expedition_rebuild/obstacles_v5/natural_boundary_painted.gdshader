shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D profile_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D painted_shale : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D painted_cap : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D terrace_earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D terrace_moss : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 camera_eye = vec3(0.0);
uniform vec3 hero_focus = vec3(0.0, -10000.0, 0.0);
uniform float occluded_coverage = 0.45;
varying vec3 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool continuous_cut = UV.y > 1.0;
	bool lip = UV.y > 1.15;
	bool mountain_cut = UV.y > 1.07 && UV.y < 1.09;
	bool terrace_wash = UV.y > 1.02 && UV.y < 1.07;
	vec4 art = texture(profile_atlas, clamp(UV, vec2(0.0), vec2(1.0)));
	if (continuous_cut) {
		// A continuous two-dimensional underprint behind the cutout strata.
		float ripple = sin((world_at.x - world_at.z) * 2.1) * 0.04;
		vec2 ink_coords = vec2((world_at.x + world_at.z) / 2.1, -world_at.y / 1.6 + ripple);
		art = vec4(texture(painted_shale, ink_coords).rgb, 1.0);
	}
	if (lip) {
		// The ground already paints the weathering. Its opaque underlap
		// should not leak dithered dots through the shadow or color pass.
		if (UV.x < 0.31) { discard; }
		art.rgb = texture(painted_cap, world_at.xz / 1.45).rgb;
	} else if (UV.y > 1.09) {
		// A second oblique reading of the same drawing breaks the
		// stretched horizontal bands where x+z is constant on a cliff.
		vec2 slate_uv = vec2((world_at.x-world_at.z)/2.84, -world_at.y/2.08);
		art.rgb = mix(art.rgb, texture(painted_shale,slate_uv).rgb, 0.49);
	}
	if (terrace_wash) {
		// Short feathered transfer of broken gravel and humus. Break
		// the outline in world space, not one identical seam per quad.
		vec3 gravel = texture(painted_cap, world_at.xz / 0.67).rgb;
		vec3 earth = texture(terrace_earth, world_at.xz * 1.1).rgb;
		vec3 moss = texture(terrace_moss, world_at.xz * 1.07).rgb;
		float seams = dot(gravel, vec3(0.50,0.32,0.18));
		float grain = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		float cover = smoothstep(0.04, 0.78, UV.x + (seams - 0.24) * 1.4);
		if (grain > cover * 0.52) { discard; }
		art.rgb = mix(mix(earth * vec3(0.43,0.45,0.32), moss * 0.54, 0.64),
			gravel * vec3(0.51,0.50,0.40), smoothstep(0.14,0.32,seams) * UV.x);
	}
	if (art.a < 0.44) { discard; }
	// Only the camera pass cuts the visibility aperture. Existing occluders,
	// lamps, and rain mirror passes don't change the physical boundary.
	vec3 aim = hero_focus - camera_eye;
	vec3 point = world_at - camera_eye;
	float t = dot(point, aim) / max(0.001, dot(aim, aim));
	float radius = length(point - t * aim);
	if (distance(camera_eye, INV_VIEW_MATRIX[3].xyz) < 0.25 && t > 0.0 && t < 1.0 && radius < 0.44 * t) {
		float visible_ink = mix(occluded_coverage, 1.0, smoothstep(0.25, 0.44, radius / t));
		float grain = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (grain > visible_ink) { discard; }
	}
	vec3 ink = art.rgb * COLOR.rgb;
	if (continuous_cut) {
		if (mountain_cut) {
			// Exposed slate is interrupted by olive rooted seams and
			// rust-brown scree near the ground foot, not a stone plinth.
			vec2 stone_id = vec2(world_at.x + world_at.z * 1.39, world_at.y * 1.40 - world_at.z * 0.37);
			vec3 flake = texture(painted_cap, stone_id * 0.91).rgb;
			vec3 roots = texture(terrace_moss, stone_id * 1.13).rgb;
			vec3 dust = texture(terrace_earth, stone_id * 1.31).rgb;
			float shade = smoothstep(0.09, 0.33, dot(flake, vec3(0.5,0.38,0.12)));
			float broken = smoothstep(0.30, 0.94, UV.x + (roots.g-0.25)*1.5);
			ink = mix(ink, flake * 0.57, (1.0-shade) * 0.54);
			ink = mix(ink * vec3(1.08,1.00,0.79), dust * vec3(0.56,0.57,0.38), 0.57*broken);
			ink = mix(ink, roots * vec3(0.84,0.91,0.52), smoothstep(0.46,0.93,shade + 0.30*(1.0-UV.x))*0.44);
		} else if (!terrace_wash) {
			float deep = smoothstep(0.025, 2.12, -world_at.y);
			ink = mix(ink * vec3(0.82,0.87,0.92), ink * vec3(0.16,0.30,0.40), deep);
		}
	}
	if (lip) {
		ink *= vec3(0.78,0.81,0.69);
	}
	// The diffuse response leaves the authored pigments readable without
	// adding a second specular highlight to the painted bevels.
	ALBEDO = ink * 0.91;
	EMISSION = ink * (terrace_wash ? 0.035 : (continuous_cut ? 0.27 : 0.12));
	ROUGHNESS = 0.98;
}
