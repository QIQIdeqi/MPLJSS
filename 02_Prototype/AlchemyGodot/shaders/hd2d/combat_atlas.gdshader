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
	float hot = smoothstep(0.30,0.98,max(dye.r,max(dye.g,dye.b)));
	// On the highest detail tier, place one dark face *inside* the original
	// cutout. Pad taps at the frame boundary, never sample another animation.
	if (detail && texel.a > 0.05 && hot < 0.87) {
		ivec2 extent = textureSize(sheet,0);
		ivec2 px = clamp(ivec2(UV*vec2(extent)),ivec2(0),extent-1);
		ivec2 size = max(extent/cells,ivec2(1));
		ivec2 origin = (px/size)*size;
		ivec2 last = min(origin + size - 1,extent-1);
		float south = texelFetch(sheet,min(last,px+ivec2(0,1)),0).a;
		float east = texelFetch(sheet,min(last,px+ivec2(1,0)),0).a;
		float shade = max(0.0,texel.a-min(south,east));
		dye *= 1.0 - shade * (1.0-hot) * 0.38;
	}
	// The coloured body receives the ambient hue. Keep the flash confined
	// to the original brightest grains, with a lower ceiling at night.
	vec3 reflected = mix(vec3(1.0),light_at_cast,0.42);
	reflected *= mix(vec3(1.0),vec3(0.88,0.92,1.05),hd2d_weather.y);
	float core = mix(1.23,1.09,hd2d_weather.y);
	ALBEDO = dye * mix(reflected,vec3(core),hot);
	ALPHA = texel.a * COLOR.a;
}
