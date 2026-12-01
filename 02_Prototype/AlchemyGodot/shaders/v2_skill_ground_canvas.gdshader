shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/v2_skill_ground.gdshaderinc"

void fragment() {
	COLOR *= ground_effect(UV);
}
