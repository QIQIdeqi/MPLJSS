shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/hd2d/regions_surface.gdshaderinc"
#include "res://shaders/hd2d/raindrops.gdshaderinc"

// R walk transition, G interior stone, B route, A water / ford. RG of
// chasm is the *exact* collision channel and the original deck mask.
uniform sampler2D cartography : filter_linear, repeat_disable;
uniform sampler2D chasm : filter_nearest, repeat_disable;
uniform bool canyon = false;
uniform bool ford_along_z = false;
uniform vec2 field_size;
uniform vec2 chunk_origin;
uniform float campaign_surface = -1.0;
uniform float wild_look = 0.0;
uniform vec3 courts[4];
varying vec3 world;
varying float depth;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	depth = -(MODELVIEW_MATRIX * vec4(VERTEX,1.0)).z;
}

// Borders follow the true octagonal sockets. Broad compass points and
// woven corner lozenges stay quiet below active warning ink.
vec3 courtyard(vec2 local, vec2 p, vec3 stone, vec3 turf, float stain, float grain, float depth_in, float detail) {
	vec2 q = vec2(4.0);
	float d = 4.0;
	for (int i = 0; i < 4; i++) {
		vec2 rel = abs((local-courts[i].xy)/max(courts[i].z,0.001));
		float octant = max(max(rel.x,rel.y),dot(rel,vec2(0.707107)));
		if (octant < d) {
			q = rel;
			d = octant;
		}
	}
	vec2 fold = vec2(max(q.x,q.y),min(q.x,q.y));
	float along_edge = min(fold.y,(fold.x-fold.y)*0.707107)/max(d,0.01);
	float rim = 1.0-smoothstep(0.060,0.074,abs(d-0.805));
	float line = step(abs(d-0.731),0.009) + step(abs(d-0.903),0.012);
	float signet;
	float braid;
	vec3 clay;
	vec3 brass;
	if (wild_look > 4.5) {
		// Ochre cloth and rope colours of the travelling pavilions.
		float dart = abs(fold.x-0.40)+1.47*fold.y;
		signet = max(step(abs(dart-0.255),0.019),step(abs(fold.x-fold.y)+abs(fold.x-0.30),0.075));
		braid = step(abs(abs(fract(along_edge*4.828)-0.5)*0.15+abs(d-0.805)-0.049),0.015);
		clay = vec3(0.43,0.225,0.15);
		brass = vec3(0.89,0.68,0.395);
	} else {
		// Twin ashlar courses, crenellations and four split spearheads.
		float tine = abs(fold.x - 0.46) + fold.y*2.2;
		signet = max(step(tine,0.15),step(abs(q.x+q.y-0.34),0.018));
		signet = max(signet,step(fold.y,0.026)*step(0.25,fold.x)*step(fold.x,0.63));
		braid = step(0.5,fract(along_edge*4.828+0.25))*step(d,0.82);
		clay = vec3(0.245,0.25,0.33);
		brass = vec3(0.69,0.60,0.40);
	}
	// A worn edge and hairline chips in the prevailing traffic direction.
	float wear = wash((p+vec2(p.y*0.28,0.0))*vec2(3.8,1.37));
	float split = step(abs(wear+grain*0.055-0.438),0.018)*step(0.64,stain);
	float clean = smoothstep(0.155,0.44,wear+0.11*grain);
	float fringe = 1.0-smoothstep(0.036,0.187,depth_in);
	float moss = fringe*smoothstep(0.49,0.76,wear+0.27*(stain-0.5)+0.11*grain);
	stone *= 0.85+0.21*stain+0.095*wear;
	stone = mix(stone,clay,0.46*rim+0.34*line);
	stone = mix(stone,brass,0.62*rim*braid*clean);
	stone = mix(stone,clay,0.26*signet*clean*detail);
	stone *= 1.0-0.21*split*detail;
	return mix(stone,turf*0.85,moss*0.79);
}

void fragment() {
	vec2 local = world.xz - chunk_origin;
	vec2 uv = local / field_size;
	vec3 facing = normalize(cross(dFdx(world), dFdy(world)));
	float slope = 1.0 - abs(facing.y);
	if (canyon) {
		vec2 legal = texture(chasm,uv).rg;
		if (legal.r > 0.5 && legal.g < 0.5) { discard; }
	}
	vec2 p = (floor(world.xz * 48.0) + 0.5) / 48.0;
	float grain = fleck(floor(p * 48.0));
	float stain = wash(p * 0.62) * 0.58 + wash(p * 2.69) * 0.42;
	float detail = 1.0 - smoothstep(8.0,18.0,depth);
	float edge = min(min(local.x, field_size.x - local.x), min(local.y, field_size.y - local.y));
	float interior = smoothstep(0.14,1.86,edge);
	vec4 mask = texture(cartography,uv);
	float walk = smoothstep(0.415,0.565,mask.r+0.047*(grain-0.5));
	float silt = wash(p*vec2(4.4,3.32)+11.0);
	float damp = mask.a + (silt-0.50)*0.155 + (grain-0.5)*0.05;
	float water = smoothstep(0.24,0.54,damp) * (1.0-walk);
	float bridge = smoothstep(0.47,0.78,mask.a) * walk;
	float path = smoothstep(0.10,0.65,mask.b+(grain-0.5)*0.08);
	float shore = smoothstep(0.067,0.30,damp) * smoothstep(0.012,0.085,mask.a) * (1.0-bridge);
	// On an open road A also carries the legacy ford guide. Do not trace
	// its rectangular ends with a band of dark marsh colour.
	shore *= 1.0-walk*max(path,0.42);
	vec3 grass = vec3(0.46,0.59,0.26);
	vec3 soil = vec3(0.77,0.57,0.38);
	vec3 slate = vec3(0.50,0.54,0.56);
	if (wild_look > 4.5) {
		grass = vec3(0.50,0.53,0.28);
		soil = vec3(0.73,0.50,0.33);
		slate = vec3(0.64,0.49,0.39);
	} else if (wild_look > 3.5) {
		grass = vec3(0.37,0.43,0.33);
		soil = vec3(0.55,0.42,0.39);
		slate = vec3(0.46,0.43,0.53);
	} else if (wild_look > 2.5) {
		grass = vec3(0.56,0.57,0.26);
		soil = vec3(0.75,0.51,0.32);
		slate = vec3(0.60,0.49,0.43);
	} else if (wild_look > 1.5) {
		grass = vec3(0.29,0.51,0.31);
		soil = vec3(0.58,0.48,0.34);
	} else if (wild_look > 0.5) {
		grass = vec3(0.36,0.55,0.35);
		slate = vec3(0.42,0.52,0.58);
	}
	grass = mix(vec3(0.43,0.56,0.31),grass,interior);
	float high = smoothstep(-0.50,0.73,world.y);
	grass *= mix(vec3(0.84,0.95,1.03), vec3(1.15,1.08,0.91),high);
	vec3 turf = meadow(p, grass, stain, grain, detail);
	// Irregular low leaf mats, ochre ground beneath broken edges and small
	// bright clover tips. Positions are world-anchored across chunk seams.
	float pocket = smoothstep(0.48,0.69,stain+0.28*(silt-0.5)+0.065*(grain-0.5));
	float heart = smoothstep(0.51,0.66,silt+0.16*grain);
	turf *= mix(vec3(1.03,1.02,0.95),vec3(0.80,0.94,0.94),pocket*heart);
	turf = mix(turf,grass*vec3(0.74,0.87,0.99),0.33*pocket*step(0.60,grain)*detail);
	turf = mix(turf,soil*vec3(0.88,0.93,0.68),0.43*(1.0-smoothstep(0.18,0.34,stain+silt*0.09)));
	turf += vec3(0.15,0.087,0.035)*step(0.93,grain)*pocket*detail;
	vec3 trail = worn_earth(p, soil, stain, grain, detail);
	vec2 brick = wild_look > 4.5 ? vec2(0.24,0.15) : vec2(0.34,0.21);
	vec2 bond = p;
	if (wild_look > 4.5) {
		bond = vec2(p.x+p.y,p.y-p.x)*0.707107;
	} else if (wild_look > 3.5) {
		bond = p.yx;
		brick = vec2(0.45,0.245);
	}
	vec3 stone = dressed_stone(bond,brick,slate,stain * 0.46,detail);
	vec3 surface = mix(turf,trail,path);
	if (wild_look > 3.5) {
		if (mask.g > 0.01) {
			stone = courtyard(p-chunk_origin,p,stone,turf,stain,grain,mask.g,detail);
			surface = mix(surface,stone,smoothstep(0.021,0.089,mask.g+(silt-0.5)*0.048));
		}
	} else if (wild_look > 2.5) {
		// Both rims are sampled from the road distance itself, so they follow
		// the caravan loops, crossroads and shared exits in every orientation.
		float rut = (1.0 - smoothstep(0.035,0.115,abs(mask.b-0.47))) * detail;
		surface *= 1.0 - rut * (0.09 + 0.13 * stain);
	} else {
		surface = mix(surface,stone,mask.g*0.91);
	}
	// Route dressing operates in continuous world space; the navigation, court,
	// wet-bank, plank and cliff masks retain their normal priority and extent.
	if (campaign_surface >= 0.0) {
		if (campaign_surface < 0.5) {
			// Quiet dry meadow in the first campaign region only. Preserve the marked
			// road, paving, wet ground and cliffs; world-space stain keeps chunk seams stable.
			float pasture = (1.0-path)*(1.0-mask.g)*(1.0-shore)*walk;
			float patch_value = 0.87 + 0.19*stain + 0.035*(grain-0.5);
			surface = mix(surface,vec3(0.58,0.61,0.39)*patch_value,pasture*0.64);
			// Harvest paths: parallel stubble in amber patches off the lane.
			float stubble = smoothstep(0.73,0.96,fract(p.x*3.3+p.y*0.6)) * smoothstep(0.45,0.68,stain);
			surface = mix(surface,vec3(0.63,0.53,0.29),stubble*0.37*(1.0-path)*walk*detail);
		} else if (campaign_surface < 1.5) {
			float rut = 1.0 - smoothstep(0.04,0.14,abs(mask.b-0.54));
			surface = mix(surface,worn_earth(p,vec3(0.56,0.39,0.27),stain,grain,detail)*(1.0-rut*0.24),walk*(0.24+0.73*path));
		} else if (campaign_surface < 2.5) {
			vec2 diag = vec2(p.x+p.y,p.y-p.x)*0.7071;
			vec3 tile = dressed_stone(diag,vec2(0.32,0.26),vec3(0.61,0.50,0.46),stain*0.42,detail);
			surface = mix(surface,tile,max(path,mask.g)*walk*0.92);
		} else if (campaign_surface < 3.5) {
			vec3 slab = dressed_stone(p.yx,vec2(0.67,0.23),vec3(0.50,0.53,0.58),stain*0.50,detail);
			surface = mix(surface,slab,walk*(0.17+0.78*max(path,mask.g)));
		} else {
			vec3 square = dressed_stone(p,vec2(0.43,0.32),vec3(0.51,0.55,0.59),stain*0.43,detail);
			vec3 street = dressed_stone(p.yx,vec2(0.22,0.12),vec3(0.42,0.47,0.52),stain*0.42,detail);
			surface = mix(surface,mix(square,street,path),walk*0.91);
		}
	}
	float step_band = 1.0-smoothstep(0.03,0.16,fract(world.y * 6.0 + grain * 0.035));
	float tread = smoothstep(0.008,0.032,slope) * path * interior;
	surface = mix(surface, mix(stone, trail, 0.22) * (1.0 - step_band * 0.27), tread);
	vec3 sand = mix(vec3(0.69,0.56,0.42),slate,0.58*stain) * (0.84 + 0.22*grain+0.10*silt);
	sand = mix(sand,grass*vec3(0.77,0.87,0.82),0.54*smoothstep(0.42,0.75,silt+0.17*grain));
	sand *= 1.0-0.21*smoothstep(0.18,0.42,damp);
	surface = mix(surface,sand,shore*0.90);
	surface = mix(surface,vec3(0.33,0.30,0.25), (1.0-walk)*0.72);
	// Terrace faces use a vertical stone course, independent of XZ stretch.
	if (slope > 0.30) {
		vec2 vertical = vec2(abs(facing.x)>abs(facing.z)? p.y : p.x,-world.y);
		surface = dressed_stone(vertical,vec2(0.43,0.16),slate*0.69,stain*0.48,detail);
	}
	// The raised crossing is a real timber deck. Continue the worn path
	// onto both banks, without a second painted bridge outside its footprint.
	surface = mix(surface,trail,bridge*path);
	vec3 base = season(surface,stain,grain,hd2d_weather.x,0.82);
	if (water > 0.0) {
		vec2 river = ford_along_z ? p.yx : p;
		vec2 wave = floor(river * vec2(6.0,27.0));
		float ripple = 0.5 + 0.5*sin(fleck(wave)*29.0 + hd2d_sun.w*1.7 + river.y*2.8);
		// Keep the pixel cells fixed but ease the moving wave through each crest.
		float glitter = smoothstep(0.938,1.0,ripple) * step(0.74,fleck(wave-8.0));
		float foam = (1.0-smoothstep(0.46,0.76,damp)) * smoothstep(0.43,0.65,ripple);
		vec3 dye = mix(vec3(0.057,0.26,0.35),vec3(0.099,0.53,0.54),stain*0.85+0.15*ripple);
		dye = mix(dye,vec3(0.27,0.63,0.57),0.72*(1.0-smoothstep(0.47,0.77,damp)));
		dye = mix(dye,vec3(0.76,0.97,0.85),max(glitter*0.85,foam*0.77));
		dye = mix(dye,vec3(0.72,0.94,1.0),rain_splashes(p)*0.68);
		base = mix(base,linear_dye(dye),water);
	}
	ALBEDO = base * sun_patch(world);
	EMISSION = base * (vec3(0.047,0.052,0.066) + water * 0.24);
	float wet = hd2d_weather.z * (1.0 - .82 * hd2d_weather.x);
	ROUGHNESS = mix(0.90-0.27*wet,0.30,water);
	SPECULAR = 0.15 + water * 0.41;
}
