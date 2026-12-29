shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/distillery_orb.gdshaderinc"

void fragment() {
	COLOR = ether(UV);
}
