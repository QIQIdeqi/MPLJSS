shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float span = 1.0;
varying vec3 field;
void vertex() {
	field = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 weight = pow(abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz),vec3(4.0));
	weight /= max(0.001,weight.x+weight.y+weight.z);
	vec3 surface = texture(rock,field.zy/span).rgb * weight.x +
		texture(rock,field.xz/span).rgb * weight.y +
		texture(rock,field.xy/span).rgb * weight.z;
	float luma = dot(surface,vec3(.2126,.7152,.0722));
	vec3 base = mix(surface,vec3(luma),.45)*tint.rgb;
	ALBEDO = base;
	EMISSION = base * .13;
	ROUGHNESS = .95;
	SPECULAR = .16;
}
