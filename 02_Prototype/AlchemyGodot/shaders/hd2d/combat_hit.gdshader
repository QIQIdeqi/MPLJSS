shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;

uniform sampler2D sprite_texture : source_color, filter_nearest;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 pixel = texture(sprite_texture,UV);
	float y = dot(pixel.rgb,vec3(0.30,0.56,0.14));
	// Keep dark lines and eye sockets intact, even across rapid contacts.
	vec3 heated = mix(vec3(0.54,0.048,0.017),vec3(1.0,0.70,0.36),smoothstep(0.17,0.94,y));
	ALBEDO = mix(pixel.rgb,heated,0.71*smoothstep(0.018,0.18,y));
	ALPHA = pixel.a * opacity;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
