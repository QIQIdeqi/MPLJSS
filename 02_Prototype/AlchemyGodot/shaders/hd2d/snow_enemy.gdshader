shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec4 hd2d_weather;
uniform sampler2D sprite_texture : source_color, filter_nearest, repeat_disable;
uniform ivec2 cells = ivec2(1);

void fragment() {
	vec4 texel = texture(sprite_texture, UV) * COLOR;
	// Ink only inside the original silhouette. Never borrow pixels from a
	// neighbouring animation cell or grow the shadow of the cutout.
	ivec2 extent = textureSize(sprite_texture, 0);
	ivec2 size = max(extent / cells, ivec2(1));
	ivec2 p = clamp(ivec2(UV * vec2(extent)), ivec2(0), extent - 1);
	ivec2 lo = (p / size) * size;
	ivec2 hi = min(lo + size - 1, extent - 1);
	ivec2 dx = ivec2(1,0);
	ivec2 dy = ivec2(0,1);
	float edge = min(min(texelFetch(sprite_texture, max(lo,p-dx), 0).a,
		texelFetch(sprite_texture, min(hi,p+dx), 0).a),
		min(texelFetch(sprite_texture, max(lo,p-dy), 0).a,
		texelFetch(sprite_texture, min(hi,p+dy), 0).a));
	float snow = smoothstep(.08,.78,hd2d_weather.x);
	ALBEDO = texel.rgb * mix(vec3(1.),vec3(.26,.22,.36),snow * (1. - edge));
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = .35;
}
