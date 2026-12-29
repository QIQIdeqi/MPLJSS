shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/distillery_acid.gdshaderinc"

void fragment() {
	COLOR = distillery_acid(UV);
}
