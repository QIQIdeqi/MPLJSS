shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define ROUTE_LANDMARK

// Keep the authored timber, statue and planter still. The palette and local
// extents below are those of campaign_v5/<region>/event.res (metres).
uniform int object_type;
uniform vec2 gust = vec2(0.0);

vec3 lean_landmark(vec3 p, vec4 ink) {
	if (object_type == 0) {
		// Only the tall middle bottle, including the stopper and highlight.
		if (abs(p.x) < .09 && p.y >= .349 && p.y < .63 && (ink.b > ink.r || ink.g > .69)) {
			p.xz += max(0., p.y - .35) * gust * .23;
		}
	} else if (object_type == 1) {
		// The linen prescription label is pinned at its top edge.
		if (p.z > .22 && (ink.r > .9 || ink.a > .6)) {
			float free_end = smoothstep(.0, .22, .425 - p.y);
			p.x += free_end * gust.x * .062;
			p.zy += free_end * vec2(.085, .035) * length(gust);
		}
	} else if (object_type == 2) {
		p.xz += max(0., p.y - .425) * gust * .29;
	} else if (object_type == 3) {
		// The right flame is already lit in the authored mesh. Never light a new lamp.
		if (ink.a > .99 && p.x > .0) {
			p.xz += max(0., p.y - .5) * gust * .4;
		}
	} else if (object_type == 4) {
		// Parchment, ink and red seal swing together beneath the iron crossbar.
		if (ink.r > .9 || (ink.r > .70 && ink.g < .34) || (ink.r < .32 && ink.a < .1)) {
			float free_end = smoothstep(.0, .40, .725 - p.y);
			p.x += free_end * gust.x * .068;
			p.zy += free_end * vec2(.11, .035) * length(gust);
		}
	} else {
		p.xz += max(0., p.y) * gust * .36;
	}
	return p;
}

#include "res://shaders/hd2d/voxel.gdshaderinc"
