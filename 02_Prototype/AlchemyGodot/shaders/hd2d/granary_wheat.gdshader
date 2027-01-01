shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform, depth_prepass_alpha;

// Pin each root in 3D, then bend its billboard in the camera's own up/right
// plane. Motion is driven by the paused encounter clock, not by global TIME.
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform float wind;
varying vec4 stalk;
varying float shine;

void vertex() {
	stalk = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	float seed = stalk.b;
	float wave = wind * 2.67 - root.x * 1.74;
	float gust = sin(wave) + 0.28 * sin(wind * 4.1 + seed * 6.28);
	shine = smoothstep(0.66, 1.24, gust);
	if (stalk.a < 0.24) {
		// Soft elliptical foot shadow, conforming to the yard.
		vec3 local = vec3((UV.x - 0.44) * 1.33, 0.0, (UV.y - 0.53) * 0.42);
		VERTEX = (MODELVIEW_MATRIX * vec4(local, 1.0)).xyz;
	} else {
		float front = step(0.75, stalk.a);
		float upper = 1.0 - UV.y;
		float height = mix(0.37, 0.52, front) * stalk.r * mix(0.55, 1.0, stalk.g);
		float width = height * mix(0.53, 0.47, front);
		float bend = (seed - 0.5) * 0.205 + 0.10 * gust;
		float x = (UV.x - 0.5) * width + height * upper * upper * bend;
		VERTEX = MODELVIEW_MATRIX[3].xyz + vec3(x, upper * height, 0.0);
	}
}

void fragment() {
	if (stalk.a < 0.24) {
		float d = length(UV * 2.0 - 1.0);
		ALBEDO = vec3(0.045,0.018,0.045);
		ALPHA = (1.0 - smoothstep(0.36,1.0,d)) * 0.63 * stalk.g;
	} else {
		// One isolated ear from the middle of the growth animation, not a
		// shrunken copy of the entire strip. The husk has its own pixel ramp.
		vec2 pixel = floor(UV * vec2(23.0,48.0));
		if (stalk.b < 0.5) { pixel.x = 22.0 - pixel.x; }
		vec2 texel = (pixel + vec2(40.5,147.5)) / vec2(textureSize(sheet,0));
		vec4 ear = texture(sheet, texel);
		vec2 blade = vec2(abs(pixel.x-10.0), 43.0-pixel.y);
		float arch = floor(blade.x * (1.52 - 0.055 * blade.x));
		if (blade.x >= 2.0 && blade.x <= 10.0 && blade.y >= arch - 2.0 && blade.y <= arch && ear.a < 0.3) {
			ear = vec4(mix(vec3(0.37,0.13,0.07),vec3(0.93,0.59,0.14),step(arch,blade.y)),1.0);
		}
		float front = step(0.75,stalk.a);
		vec3 shade = mix(vec3(0.72,0.48,0.27),vec3(1.03,0.88,0.64),front);
		float rim = 1.0 - smoothstep(0.15,0.92,UV.y);
		ALBEDO = ear.rgb * shade * (0.77 + rim * 0.23 + shine * rim * 0.23);
		ALPHA = step(0.36,ear.a) * smoothstep(0.02,0.85,stalk.g);
	}
}
