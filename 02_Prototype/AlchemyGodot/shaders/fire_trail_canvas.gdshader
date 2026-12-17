shader_type canvas_item;
#include "res://shaders/fire_trail.gdshaderinc"
void fragment() {
	COLOR = trail_ink(UV);
}
