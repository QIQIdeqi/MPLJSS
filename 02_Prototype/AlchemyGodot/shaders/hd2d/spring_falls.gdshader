shader_type spatial;
render_mode cull_back, diffuse_burley;

global uniform vec4 hd2d_weather;
global uniform vec4 hd2d_sun;
instance uniform float card_opacity = 1.0;
varying vec3 stream;

void vertex() {
	// Unit cube centred on (0,-.5,0) in the local frame of the rock lip.
	float t = 0.5 - VERTEX.y;
	VERTEX.y = 0.01 - t * 2.095;
	VERTEX.x *= .795 + .08 * t * t;
	VERTEX.z = VERTEX.z * .156 + t * (.19 + .125*t);
	stream = VERTEX;
}

float noise1(float n) {
	return fract(sin(n * 73.48) * 437.431);
}

void fragment() {
	// Same coverage as the rock. Keep the stream in the opaque depth pass.
	if (card_opacity < 1. && fract(dot(floor(FRAGCOORD.xy), vec2(.75488, .56984))) > card_opacity) {
		discard;
	}
	float clock = hd2d_sun.w;
	vec2 cell = floor(stream.xy*33.);
	float x = cell.x;
	float lane = noise1(x);
	// Bands accelerate over the edge. A thin lip and denser foam catch the light.
	float depth = sqrt(max(0.,-cell.y/33.));
	float phase = fract(depth*1.68 - clock*(1.9+lane*.44) + noise1(x+77.));
	float lace = step(.76,phase) * step(.29,lane);
	float pool = smoothstep(1.25,1.44,depth + lane*.09);
	float brim = 1. - smoothstep(0.,.33,depth);
	vec3 water = mix(vec3(.015,.203,.245),vec3(.065,.451,.457),lane);
	water = mix(water,vec3(.44,.846,.78),.34*step(.6,lane)+.36*lace);
	water = mix(water,vec3(.69,.94,.88),.85*max(pool,brim));
	ALBEDO = water;
	EMISSION = water*(.16 + .12*hd2d_weather.y + .08*lace);
	ROUGHNESS = .46;
	SPECULAR = .28;
}
