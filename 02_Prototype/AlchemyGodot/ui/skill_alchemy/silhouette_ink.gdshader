shader_type canvas_item;
render_mode unshaded;

// The paper and dark roster stamp the same drawing with different ink.
uniform vec4 stamp_ink : source_color = vec4(1.0);

void fragment() {
	COLOR = vec4(stamp_ink.rgb, COLOR.a * stamp_ink.a);
}
