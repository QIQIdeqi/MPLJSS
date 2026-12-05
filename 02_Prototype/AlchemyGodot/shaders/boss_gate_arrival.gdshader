shader_type canvas_item;
render_mode unshaded;

uniform vec2 origin = vec2(0.5);
uniform float aspect = 1.7778;
uniform float age = 2.1;

void fragment() {
	vec2 center = (UV - vec2(0.5)) * vec2(aspect, 1.0);
	vec2 q = (UV - origin) * vec2(aspect, 1.0);
	float dist = length(q);
	float entry = 1.0 - smoothstep(0.02, 0.30, age);
	float wash = 1.0 - smoothstep(0.08, 1.44, age);
	float edge = smoothstep(0.24, 0.64, length(center / vec2(aspect, 1.0)));
	float backdrop = (0.13 + 0.53 * edge) * wash;

	float radius = 0.04 + age * 1.78;
	float shell = exp(-abs(dist - radius) * 99.0);
	float wake = exp(-abs(dist - radius + 0.045) * 19.0);
	float travel = 1.0 - smoothstep(0.37, 1.13, age);
	float wave = (shell * 0.82 + wake * 0.15) * travel;

	float crack = exp(-abs(q.x + 0.008 * sin(q.y * 39.0)) * 87.0);
	float crown = 1.0 - smoothstep(0.0, 0.82, abs(q.y + 0.19));
	float flare = (0.29 + 0.51 * exp(-dist * 4.6) + 0.2 * crack * crown) * entry;
	float light = clamp(wave + flare, 0.0, 0.86);
	vec3 ink = vec3(0.05, 0.08, 0.14);
	vec3 gold = vec3(1.0, 0.82, 0.52);
	vec3 ice = vec3(0.69, 0.95, 0.98);
	vec3 radiance = mix(ice, gold, clamp(flare * 1.7, 0.0, 1.0));
	float a = light + backdrop * (1.0 - light);
	COLOR = vec4(mix(ink, radiance, light / max(a, 0.001)), a);
}
