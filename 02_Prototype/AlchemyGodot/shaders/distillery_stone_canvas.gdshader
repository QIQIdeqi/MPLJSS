shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/distillery_stone.gdshaderinc"

void fragment() {
	COLOR = distillery_stone(UV);
}
