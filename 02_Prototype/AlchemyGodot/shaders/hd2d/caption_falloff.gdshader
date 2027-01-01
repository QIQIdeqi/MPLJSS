shader_type canvas_item;
render_mode unshaded;
void fragment() {
    COLOR.a *= smoothstep(0.0, 0.18, min(UV.y, 1.0 - UV.y));
}
