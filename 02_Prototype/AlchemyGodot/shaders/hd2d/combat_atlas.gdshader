shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;

#include "res://shaders/hd2d/open_sky.gdshaderinc"
global uniform vec4 hd2d_weather;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform ivec2 cells = ivec2(6,4);
uniform int facing = 0;
uniform bool detail = false;
varying vec3 light_at_cast;

void vertex() {
	// SpriteBase3D normally constructs this transform in its material. A
	// pitched plane, armour behind the player and slope-clipped mesh retain
	// their supplied basis. Only explicit camera-facing cards turn.
	if (facing != 0) {
		vec3 scale = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		vec3 normal = INV_VIEW_MATRIX[2].xyz;
		if (facing == 2) {
			up = vec3(0.0,1.0,0.0);
			normal = normalize(cross(right,up));
		}
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right*scale.x,0.0), vec4(up*scale.y,0.0),
			vec4(normal*scale.z,0.0), MODEL_MATRIX[3]);
	}
	light_at_cast = sun_patch(MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec4 texel = texture(sheet, UV);
	vec3 dye = texel.rgb * COLOR.rgb;
	float peak = max(dye.r,max(dye.g,dye.b));
	float core = smoothstep(.70,1.0,peak) * smoothstep(.48,.94,texel.a);
	// Separate the translucent baked light from the opaque pigment. Preserve
	// small white sparks, but don't turn the whole spray into a white veil.
	float luma = dot(dye,vec3(.23,.68,.09));
	dye = max(vec3(0.0),mix(vec3(luma),dye,1.24 - .16*core));
	// Two texels on the shaded side give the shape a lower lip on pale
	// ground. Clamp to this animation cell, including single-frame crops.
	float snow = smoothstep(.08,.78,hd2d_weather.x);
	if (detail && texel.a > 0.16) {
		ivec2 extent = textureSize(sheet,0);
		ivec2 px = clamp(ivec2(UV*vec2(extent)),ivec2(0),extent-1);
		ivec2 size = max(extent/cells,ivec2(1));
		ivec2 origin = (px/size)*size;
		ivec2 last = min(origin + size - 1,extent-1);
		float south = texelFetch(sheet,min(last,px+ivec2(0,1)),0).a;
		float east = texelFetch(sheet,min(last,px+ivec2(1,0)),0).a;
		float shade = smoothstep(.10,.92,texel.a - (south*.67 + east*.33));
		dye *= 1.0 - shade * mix(.66 + .20*snow,.26 + .34*snow,core);
	}
	float night = hd2d_weather.y;
	vec3 reflected = mix(vec3(1.0),light_at_cast,.54);
	reflected *= mix(vec3(.94,.95,.99),vec3(.76,.81,.92),night);
	ALBEDO = dye * mix(reflected,vec3(mix(1.34,1.05,night)),core);
	// Shape the authored glow only. The animation still owns the entire fade.
	float body = smoothstep(.02,.53,texel.a);
	// Strengthen translucent pigment against snow, retaining bright cores.
	ALBEDO *= 1.0 - .24 * snow * (1.0 - body);
	ALPHA = texel.a * COLOR.a * mix(.63 - .11*night,1.0,body);
}
