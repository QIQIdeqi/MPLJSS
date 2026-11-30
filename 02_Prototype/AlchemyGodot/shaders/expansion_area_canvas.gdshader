shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/expansion_area.gdshaderinc"

void fragment() {
	COLOR = ground_ink(UV);
}
