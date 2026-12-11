shader_type canvas_item;
render_mode unshaded;
uniform vec4 family : source_color = vec4(1.0,0.62,0.23,1.0);
uniform float energized = 0.0;
uniform float original_seal = 0.0;
uniform float full = 1.0;
void fragment() {
	vec4 art = texture(TEXTURE, UV);
	vec2 p = UV-vec2(0.5);
	float r = length(p*vec2(1.0,0.99));
	float glass = 1.0 - smoothstep(0.389,0.409,r);
	float luma = dot(art.rgb,vec3(0.3,0.59,0.11));
	float sheen = max(0.0,1.0-length((p+vec2(0.17,0.22))*vec2(2.0,2.7))*2.1);
	float collar = smoothstep(0.24,0.40,r);
	vec3 ink = family.rgb * (0.10+0.29*sheen+collar*(0.15+0.58*luma));
	ink += 0.42*pow(sheen,4.0);
	vec3 color = mix(art.rgb,ink,glass*(1.0-original_seal));
	color += family.rgb * glass * energized * (0.35+0.55*(1.0-smoothstep(0.0,0.35,r)));
	color=mix(vec3(luma*0.50),color,0.36+0.64*full);
	COLOR=vec4(color,art.a);
}
