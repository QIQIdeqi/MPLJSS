shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/expansion_area.gdshaderinc"

void fragment() {
	vec4 pixel = ground_ink(UV);
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a;
}
