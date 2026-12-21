shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;

// The moving landlord can stand directly in front of the player. Read the
// opaque depth only for the player's own quad, leaving visible pixels alone.
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D portrait : source_color, filter_nearest, repeat_disable;

void fragment() {
	float front = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 texel = texture(portrait, UV);
	// Reversed Z. Allow for quantization of the player's own depth.
	if (front <= FRAGCOORD.z + 0.000015 || texel.a < 0.35) {
		discard;
	}
	ALBEDO = mix(texel.rgb, vec3(1.0, 0.66, 0.24), 0.18);
	ALPHA = 0.85 * texel.a;
}
