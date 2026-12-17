// Whole-field PixelFX remixes. Time is provided by combat, including pause and frame stepping.
// One pass stores translucent paint and emitted light separately (premultiplied output).
uniform float beat = -1.0;
uniform vec2 pivot = vec2(0.5);
uniform float aspect = 1.77778;
uniform float potency = 0.0;
uniform float emission = 1.0;

vec2 plane(vec2 uv) {
	// Keep the art cells square even when the window is wider than 16:9.
	vec2 grid = vec2(aspect, 1.0) * 324.0;
	return ((floor(uv * grid) + 0.5) / grid - pivot) * vec2(aspect, 1.0);
}
float extent() {
	return length(max(pivot, 1.0 - pivot) * vec2(aspect, 1.0));
}
float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return 1.0 / (1.0 + x*x); }
float seed(vec2 v) {
	vec3 h = fract(v.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx+33.33);
	return fract((h.x + h.y)*h.z);
}
float mist(vec2 p) {
	vec2 cell = floor(p);
	vec2 w = fract(p);
	w *= w * (3.0 - 2.0*w);
	return mix(mix(seed(cell), seed(cell+vec2(1,0)), w.x),
	           mix(seed(cell+vec2(0,1)), seed(cell+vec2(1,1)), w.x), w.y);
}
float plume(vec2 p) {
	return 0.56*mist(p) + 0.28*mist(p*2.13 + vec2(5.7,3.1)) + 0.16*mist(p*4.6);
}
mat2 turn(float a) {
	float c = cos(a), s = sin(a);
	return mat2(vec2(c,s), vec2(-s,c));
}
float steps(float x, float count) { return floor(sat(x)*count) / count; }
// A screenful of tiny, independently timed cross glints. The input coordinates
// follow the element (e.g. angular current), not the terrain.
float fleck(vec2 p, float time) {
	vec2 c = floor(p);
	float r = seed(c);
	vec2 a = abs(fract(p) - 0.22 - 0.56*vec2(r,seed(c+31.75)));
	float s = 0.025+0.075*sq(sin(3.14*(time+r)))*r;
	return (1.0 - smoothstep(s*0.35, s, min(a.x,a.y)*2.6+max(a.x,a.y)*0.36)) * smoothstep(0.45,0.93,r);
}
vec4 paint(vec3 ink, float alpha, vec3 light) {
	float fade = smoothstep(-1.0, -0.70, beat)*(1.0-smoothstep(0.62, 1.0, beat));
	return vec4(ink*alpha + light*emission, alpha) * fade * mix(0.62, 1.0, emission);
}
