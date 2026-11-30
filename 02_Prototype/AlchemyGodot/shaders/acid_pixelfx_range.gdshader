shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
#include "res://shaders/acid_pixelfx_pool.gdshaderinc"

void fragment() {
	vec4 wet = acid_pool(UV);
	if (wet.a <= 0.0) { discard; }
	ALBEDO = wet.rgb;
	ALPHA = wet.a;
}
