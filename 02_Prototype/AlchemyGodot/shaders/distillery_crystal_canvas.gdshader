shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/distillery_crystal.gdshaderinc"

void fragment() {
	COLOR = crystal(UV);
}
