shader_type canvas_item;
render_mode unshaded;
global uniform vec4 hd2d_weather;
global uniform vec4 hd2d_sun;

// This pass lives inside the 3-D viewport, before the dialogue and HUD.
void fragment() {
	vec2 uv = UV;
	vec2 lens = (uv - vec2(.5,.46)) * vec2(1.06, 1.0);
	float edge = smoothstep(.30, .78, length(lens));
	float glint = (1.0 - smoothstep(0.0, .58, length(uv - vec2(.15, -.12)))) * hd2d_sun.z;
	vec3 ink = mix(vec3(.017,.033,.074), vec3(.022,.035,.103), hd2d_weather.y);
	float dark = edge * (.20 + .12 * uv.y);
	float amber = glint * .055;
	float sum = dark * (1.0 - glint) + amber;
	COLOR = vec4(mix(ink, vec3(1.0,.71,.34), amber / max(sum,.0001)), sum);
}
