shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;

uniform sampler2D sprite_texture : source_color, filter_nearest;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform bool grain_fade = false;

void fragment() {
	vec4 pixel = texture(sprite_texture,UV);
	float y = dot(pixel.rgb,vec3(0.30,0.56,0.14));
	// Keep dark lines and eye sockets intact, even across rapid contacts.
	vec3 heated = mix(vec3(0.54,0.048,0.017),vec3(1.0,0.70,0.36),smoothstep(0.17,0.94,y));
	ALBEDO = mix(pixel.rgb,heated,0.71*smoothstep(0.018,0.18,y));
	ALPHA = pixel.a * opacity;
	if (grain_fade) {
		// Keep the same flecks attached to each texel as the straw shrinks.
		vec2 texel = floor(UV * vec2(textureSize(sprite_texture, 0)));
		float grain = fract(52.982 * fract(dot(texel, vec2(0.06711, 0.005837))));
		float rim = 1.0 - smoothstep(0.0, 0.13, opacity - grain);
		ALBEDO = mix(pixel.rgb, vec3(1.0, 0.58, 0.12), rim * (1.0 - opacity));
		ALPHA = pixel.a * step(grain, opacity);
	}
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
