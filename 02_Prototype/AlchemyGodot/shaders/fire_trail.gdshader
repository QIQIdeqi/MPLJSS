shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/fire_trail.gdshaderinc"
void fragment() {
	vec4 value = trail_ink(UV);
	ALBEDO = value.rgb;
	ALPHA = value.a;
}
