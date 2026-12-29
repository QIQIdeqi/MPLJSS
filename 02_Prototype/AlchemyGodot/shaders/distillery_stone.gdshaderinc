// Both views project a block of radius "pose.x" onto the camera plane.
// The stone turns underneath a fixed light. Negative and positive halves of
// the same fault line are reused for the two pieces of a broken geode.
uniform vec4 pose; // radius, cos(angle), sin(angle), opacity
uniform int kind;
uniform float half_sign;
uniform vec4 outline : source_color = vec4(.056,.076,.178,1.);
uniform vec4 basalt : source_color = vec4(.144,.182,.360,1.);
uniform vec4 slate : source_color = vec4(.367,.486,.737,1.);
uniform vec4 high : source_color = vec4(.697,.837,.988,1.);
uniform vec4 glow : source_color = vec4(.224,.933,1.,1.);
uniform vec4 heart : source_color = vec4(1.,.526,.167,1.);
uniform vec4 glint : source_color = vec4(.94,1.,1.,1.);

float box_edge(vec2 p) {
	return max(abs(p.x),abs(p.y));
}

// A raised square face, a recessed diamond stamp and two exposed sides.
vec4 quarry_block(vec2 p, vec2 sun) {
	float silhouette = max(box_edge(p),abs(p.x+p.y)-.29);
	if (silhouette>1.) { return vec4(0.); }
	vec2 q = p+vec2(.15,-.15);
	float rim = box_edge(q);
	float facing = dot(sun,abs(q.x)>abs(q.y) ? vec2(sign(q.x),0.) : vec2(0.,sign(q.y)));
	float k = dot(q,sun);
	vec3 c = k>.14 ? slate.rgb : mix(slate.rgb,basalt.rgb,.56);
	if (q.x+q.y<-.43) { c = mix(c,high.rgb,.27); }
	if (rim>.85) {
		c = mix(basalt.rgb,slate.rgb,clamp(.29+facing*.56,0.,1.));
		if (abs(q.x+q.y)<.065 || rim<.89) { c = outline.rgb; }
		if (abs(rim-1.02)<.039) { c = glow.rgb; }
	} else if (rim>.71) {
		c = facing>.42 ? glint.rgb : (facing>-.16 ? high.rgb : basalt.rgb);
	} else {
		float mark = abs(q.x)+abs(q.y);
		if (mark<.54 || rim>.64) { c = outline.rgb; }
		if (mark<.44) { c = glow.rgb; }
		if (mark<.30) { c = basalt.rgb; }
		if (mark<.15 || min(abs(q.x),abs(q.y))>.46) { c = glint.rgb; }
	}
	if (silhouette>.945) { c = outline.rgb; }
	return vec4(c,pose.w);
}

vec4 distillery_stone(vec2 uv) {
	if (kind==0) {
		vec2 grid = vec2(16.,7.);
		vec2 footprint = (floor((uv*2.-1.)*grid)+.5)/grid;
		float dist = length(footprint);
		return vec4(outline.rgb,pose.w*(1.-smoothstep(.62,1.,dist)));
	}
	float scale = kind==113 ? 1.44 : 1.04;
	float cells = clamp(floor(pose.x*.64),10.,30.);
	vec2 grid = (floor((uv*2.-1.)*cells*scale)+.5)/cells;
	mat2 inverse_turn = mat2(vec2(pose.y,-pose.z),vec2(pose.z,pose.y));
	vec2 p = inverse_turn*grid;
	vec2 sun = inverse_turn*vec2(-.57,-.82);
	if (kind==113) { return quarry_block(p,sun); }
	// Angular teeth live on the same rotating axle as the stone inside.
	if (kind==112) {
		vec2 tooth = abs(p);
		tooth = vec2(max(tooth.x,tooth.y),min(tooth.x,tooth.y));
		if (tooth.y>tooth.x*.4142) {
			tooth = vec2(tooth.x+tooth.y,tooth.x-tooth.y)*.7071;
		}
		if (length(p)>.67) {
			float edge = tooth.x+tooth.y*1.71;
			if (edge>1.) { return vec4(0.); }
			vec3 blade = tooth.y<.058 ? glint.rgb : glow.rgb;
			if (edge>.943) { blade = outline.rgb; }
			return vec4(blade,pose.w);
		}
		p *= 1.5;
	}
	// Twelve broad planes cut the edge. A second, off-centre cut creates
	// uneven stone plates. Bright ridges are always on the side facing up.
	float angle = atan(p.y,p.x);
	float cut = floor(angle*1.90986+.5)*.523599;
	vec2 normal = vec2(cos(cut),sin(cut));
	float rim = dot(p,normal);
	if (rim>.967) { return vec4(0.); }
	float light = dot(normal,sun);
	vec2 face = p+vec2(.105,.119);
	vec2 cut_face = vec2(face.x*.94+face.y*.34,face.y*.94-face.x*.34);
	float inset = max(box_edge(cut_face),.715*(abs(cut_face.x)+abs(cut_face.y)));
	vec3 c = mix(basalt.rgb,slate.rgb,.5+floor(light*3.)*.148);
	if (light>.67) { c = high.rgb; }
	if (rim>.82) { c = light>.48 ? high.rgb : basalt.rgb; }
	if (rim>.877 && light>.2) { c = light>.76 ? glint.rgb : glow.rgb; }
	if (inset<.60) {
		c = mix(slate.rgb,high.rgb,.13+floor(dot(face,sun)*3.)*.12);
		if (cut_face.y>.16-.54*cut_face.x) { c = mix(c,basalt.rgb,.59); }
		if (inset>.526) { c = dot(face,sun)>.12 ? high.rgb : basalt.rgb; }
	}
	float fault = p.x+.118-abs(p.y+.26)*.62+max(p.y-.1,0.)*1.19;
	float fork = abs(p.y-.27*abs(p.x)-.074);
	float seam = min(abs(fault),fork*1.7+.017);
	bool split = kind==120;
	if (kind==115) {
		// Three bright fault lines meet at the core of the forking stone.
		seam = min(abs(p.x)+max(p.y,0.),abs(p.y-.577*abs(p.x)))*.68;
	}
	if (fault*half_sign<0.) { return vec4(0.); }
	if (seam<(split ? .128 : .075)) { c = outline.rgb; }
	if (seam<(split ? .085 : .039)) { c = split ? heart.rgb : glow.rgb; }
	if (split && abs(fault)<.032) { c = glint.rgb; }
	float crystal = 1.52*abs(p.x)+abs(p.y);
	if (crystal<.405) { c = outline.rgb; }
	if (crystal<.324) { c = split ? heart.rgb : glow.rgb; }
	if (crystal<.190 || (crystal<.30 && dot(p,sun)>.104)) { c = glint.rgb; }
	if (rim>.922) { c = outline.rgb; }
	return vec4(c,pose.w);
}
