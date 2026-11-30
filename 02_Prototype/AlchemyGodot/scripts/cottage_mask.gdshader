shader_type canvas_item;
render_mode unshaded;

uniform vec2 hull[6];
uniform int hull_size = 0;
uniform vec2 viewport_size;
uniform float mask_alpha = 0.0;
uniform vec4 mask_color : source_color = vec4(0.0431373, 0.0549020, 0.0862745, 1.0);
uniform sampler2D walker_texture : filter_nearest, repeat_disable;
uniform vec4 walker_region;
uniform mat3 screen_to_walker;
uniform bool preserve_walker = false;
uniform bool walker_flip_h = false;

void fragment() {
	vec2 point = UV * viewport_size;
	float distance_to_outside = 100000.0;
	for (int i = 0; i < hull_size; i++) {
		vec2 a = hull[i];
		vec2 b = hull[(i + 1) % hull_size];
		vec2 edge = b - a;
		vec2 difference = point - a;
		float side = (edge.x * difference.y - edge.y * difference.x) / max(length(edge), 0.001);
		distance_to_outside = min(distance_to_outside, side);
	}
	float darkness = 1.0 - smoothstep(-14.0, 3.5, distance_to_outside);
	if (preserve_walker && darkness > 0.0) {
		vec3 projected = screen_to_walker * vec3(point, 1.0);
		vec2 sprite_uv = projected.xy / projected.z;
		if (all(greaterThanEqual(sprite_uv, vec2(0.0))) && all(lessThan(sprite_uv, vec2(1.0)))) {
			vec2 frame_pixel = floor(sprite_uv * walker_region.zw);
			if (walker_flip_h) {
				frame_pixel.x = walker_region.z - 1.0 - frame_pixel.x;
			}
			vec2 atlas_pixel = walker_region.xy + frame_pixel;
			float walker_alpha = texelFetch(walker_texture, ivec2(atlas_pixel), 0).a;
			darkness *= 1.0 - walker_alpha;
		}
	}
	COLOR = vec4(mask_color.rgb, darkness * mask_alpha);
}
