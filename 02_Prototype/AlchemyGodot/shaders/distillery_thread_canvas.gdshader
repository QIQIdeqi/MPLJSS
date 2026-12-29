shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/distillery_thread.gdshaderinc"
void fragment() {
	COLOR = silk(UV);
}
