shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/v2_skill_ground.gdshaderinc"

void fragment() {
	vec4 pixel = ground_effect(UV);
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a;
}
