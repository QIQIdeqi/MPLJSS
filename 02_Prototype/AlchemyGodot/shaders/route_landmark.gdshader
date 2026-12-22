shader_type canvas_item;

// Same pivots as the voxel props, mapped onto the classic 96x96 sprites.
uniform int object_type;
uniform vec2 gust = vec2(0.0);

void fragment() {
	vec2 at = UV;
	vec2 shift = vec2(gust.x, gust.y * .45);
	if (object_type == 0) {
		float bottle = (1. - smoothstep(.046, .09, abs(at.x - .456))) *
			smoothstep(.26, .35, at.y) * (1. - smoothstep(.35, .55, at.y));
		at -= shift * bottle * .048;
	} else if (object_type == 1) {
		float flap = (1. - smoothstep(.052, .105, abs(at.x - .426))) *
			smoothstep(.45, .61, at.y) * (1. - smoothstep(.65, .73, at.y));
		at -= vec2(shift.x, -length(gust) * .55) * flap * .045;
	} else if (object_type == 2) {
		at -= shift * .128 * (1. - smoothstep(.09, .48, at.y));
	} else if (object_type == 3) {
		float flame = (1. - smoothstep(.04, .085, abs(at.x - .56))) *
			smoothstep(.2, .3, at.y) * (1. - smoothstep(.30, .44, at.y));
		at -= shift * flame * .05;
	} else if (object_type == 4) {
		float page = (1. - smoothstep(.088, .138, abs(at.x - .465))) *
			smoothstep(.31, .56, at.y) * (1. - smoothstep(.59, .665, at.y));
		at -= vec2(shift.x, -length(gust) * .55) * page * .06;
	} else {
		at -= shift * .21 * (1. - smoothstep(.1, .88, at.y));
	}
	COLOR = texture(TEXTURE, clamp(at, vec2(.001), vec2(.999)));
}
