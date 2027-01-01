shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/hd2d/regions_surface.gdshaderinc"

uniform vec3 camera_eye;
uniform vec3 hero_focus;
uniform vec2 chunk_size;
uniform vec2 chunk_origin;
uniform int district = 0;
uniform float occluded_coverage = 0.45;
varying vec3 world;
varying vec3 normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	// Terrain is continuous. Keep a local sightline through ledges while a
	// separate opaque shadow pass leaves adjacent paths and actors grounded.
	vec3 eye = camera_eye-hero_focus;
	float t = dot(world-hero_focus,eye) / max(dot(eye,eye),0.0001);
	if (t > 0.0 && t < 1.0) {
		// Protect the whole silhouette from speckling. The capsule follows
		// the camera pitch and has a short, soft edge only outside the actor.
		vec3 local = world - (hero_focus + eye*t);
		vec3 up = normalize(vec3(0.,1.,0.) - eye * (eye.y / max(dot(eye,eye),.0001)));
		float radius = length(local - up*clamp(dot(local,up),-.14,.12));
		float inner = smoothstep(.213,.316,radius);
		float coverage = inner * mix(occluded_coverage,1.0,smoothstep(.316,.45,radius));
		if (fleck(floor(FRAGCOORD.xy)) >= coverage) { discard; }
	}
	float top = step(0.5,normal.y);
	vec2 side = vec2(abs(normal.x)>0.5?world.z:world.x,-world.y);
	vec2 p = mix(side,world.xz,top);
	p = (floor(p*40.0)+0.5)/40.0;
	float grain = fleck(floor(p*40.0));
	float patch = wash(p*1.67) * 0.45 + wash(p*0.68) * 0.55;
	vec2 vein = vec2(p.x+0.49*p.y, p.y-0.29*p.x);
	float chip = wash(vein*vec2(2.9,5.2));
	vec3 slate = mix(vec3(0.30,0.345,0.42),vec3(0.57,0.57,0.59),patch*0.75+chip*0.25);
	float meadow_weight = smoothstep(0.38,0.62,patch+0.19*(chip-0.50)+0.065*grain);
	vec3 moss = mix(vec3(0.215,0.34,0.235),vec3(0.46,0.56,0.25),patch*0.64+chip*0.36);
	if (district != 0) {
		vec2 local = world.xz - chunk_origin;
		vec2 border = min(local,chunk_size-local);
		float mix_in = smoothstep(0.15,2.2,min(border.x,border.y));
		vec3 ochre = district == 1 ? vec3(1.29,1.13,0.91) : vec3(1.32,1.03,0.84);
		slate *= mix(vec3(1.0),district == 3 ? vec3(0.78,0.84,0.97) : ochre,mix_in);
		moss *= mix(vec3(1.0),district == 3 ? vec3(0.70,0.82,0.99) : vec3(1.13,0.94,0.84),mix_in);
	}
	vec3 rock = dressed_stone(side,vec2(0.44,0.17),slate,0.30*patch,1.0);
	float hair = fleck(floor(vein*vec2(24.0,36.0)));
	float vein_cut = (1.0-smoothstep(0.006,0.027,abs(chip-0.32)))*step(0.24,grain);
	vec3 cap = mix(slate*1.09*(1.0-0.21*vein_cut),moss,meadow_weight);
	cap *= 0.97 + 0.066*hair + 0.042*step(0.68,chip);
	cap = mix(cap,vec3(0.65,0.66,0.35),0.33*step(0.89,hair)*step(0.75,chip));
	vec3 dye = mix(rock,cap,top);
	if (UV.x > 3.5) {
		dye *= mix(vec3(0.27,0.36,0.47),vec3(0.80,0.85,0.87),smoothstep(-2.17,-0.18,world.y));
	} else if (UV.x > 2.5) {
		// The sealed grove isn't paving. Painted needle beds, torn moss
		// and ochre litter follow world space over the small root shelves.
		vec2 soil_uv = (floor(world.xz*48.)+.5)/48.;
		float wax = wash(soil_uv*vec2(3.16,5.18));
		float needle = fleck(floor((soil_uv+vec2(soil_uv.y*.38,0.))*vec2(11.,39.)));
		float bed = smoothstep(.30,.71,patch*.6 + wax*.4 + (grain-.5)*.14);
		vec3 humus = meadow(soil_uv,vec3(.285,.448,.246),chip*.4+patch*.6,grain,1.);
		humus = mix(humus,vec3(.36,.30,.17)*(.8+.38*needle),bed*.64);
		humus = mix(humus,vec3(.65,.58,.23),step(.956,needle)*smoothstep(.29,.63,wax)*.66);
		dye = mix(humus,moss,.22);
	} else if (UV.x > 1.5) {
		dye = mix(dye,vec3(0.58,0.53,0.44),0.41);
	}
	dye *= 0.92 + 0.13*grain;
	dye *= top > 0.5 ? 1.0 : mix(0.73,1.04,UV.y);
	vec3 base = season(dye,patch,grain,hd2d_weather.x,top * step(0.0,world.y));
	ALBEDO = base * sun_patch(world);
	EMISSION = base * vec3(0.042,0.052,0.070);
	ROUGHNESS = 0.92 - 0.24 * hd2d_weather.z * (1.0 - top * step(0.0,world.y) * hd2d_weather.x);
	SPECULAR = 0.17;
}
