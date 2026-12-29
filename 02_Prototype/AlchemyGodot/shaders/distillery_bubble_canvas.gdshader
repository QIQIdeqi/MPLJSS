shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/distillery_bubble.gdshaderinc"

void fragment() {
	COLOR = water_film(UV);
}
