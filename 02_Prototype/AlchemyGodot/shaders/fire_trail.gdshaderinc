// Each sample is a point on the same path. Taking the strongest coverage
// instead of compositing one disk per step keeps turns and stops translucent.
uniform int count = 0;
uniform vec4 path[32];
uniform vec2 span;
uniform vec2 low;
uniform float width_px;
uniform float seconds;
vec4 trail_ink(vec2 uv) {
	vec2 p = low + uv * span;
	float core = 0.0;
	float shadow = 0.0;
	vec4 a = path[0];
	for (int i=0; i<count; ++i) {
		vec4 b = path[i];
		vec2 edge = b.xy - a.xy;
		float t = clamp(dot(p-a.xy,edge) / max(dot(edge,edge),0.001),0.0,1.0);
		vec4 at = mix(a,b,t);
		float d = length(p-at.xy) / max(1.0,width_px * at.w);
		shadow = max(shadow, at.z * (1.0 - smoothstep(0.24,1.0,d)));
		core = max(core, at.z * (1.0 - smoothstep(0.0,0.53,d)));
		a = b;
	}
	vec2 grain = floor(p * 0.40);
	float flicker = sin(grain.x * 0.47 + seconds * 4.3) * cos(grain.y * 0.71 - seconds * 2.8);
	float charred = clamp(core * (0.85 + flicker * 0.24),0.0,1.0);
	vec3 color = mix(vec3(0.042,0.019,0.009),vec3(0.84,0.26,0.025),charred);
	return vec4(color, shadow * (0.42 + charred * 0.30));
}
