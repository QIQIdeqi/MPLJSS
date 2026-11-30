shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/acid_pixelfx_pool.gdshaderinc"

void fragment() {
	COLOR *= acid_pool(UV);
}
