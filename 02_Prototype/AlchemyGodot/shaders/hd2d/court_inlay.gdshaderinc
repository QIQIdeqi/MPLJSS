// Eight identical compass sectors at the rim, one heraldic mark in the
// centre of each district. Keep the clay and brass unlit by emission.
float cut_line(float d, float w) {
	return 1.0-smoothstep(w,w+.014,abs(d));
}

float crest(vec2 delta, int area, bool training) {
	vec2 q = vec2(abs(delta.x),delta.y);
	float r = length(q);
	float stem = max(q.x,abs(q.y)-.54);
	float sigil = 0.0;
	if (training) {
		// Three overlapping alchemical orbits.
		float disc = min(abs(distance(q,vec2(0,-.23))-.37),abs(distance(q,vec2(.20,.115))-.37));
		sigil = cut_line(disc,.017);
	} else if (area == 0) {
		// Ear of wheat.
		float grain = mod(q.y+.6,.25)-.125;
		float husk = abs(q.x-.14) + abs(grain-.41*(q.x-.14))*1.7;
		sigil = max(cut_line(stem,.014), step(husk,.117)*step(abs(q.y+.10),.50));
	} else if (area == 1) {
		// Cart-wheel hub, alternating spokes.
		float axis = min(q.x,abs(q.y));
		float spokes = min(axis,abs(q.x-abs(q.y))*.707);
		sigil = max(cut_line(r-.43,.036),cut_line(r-.13,.035));
		sigil = max(sigil,cut_line(spokes,.022)*step(.16,r)*step(r,.44));
	} else if (area == 2) {
		// Four-lobed garden rose with a central jewel.
		vec2 fold = vec2(max(q.x,abs(q.y)),min(q.x,abs(q.y)));
		float lobe = length((fold-vec2(.33,0.))*vec2(.75,1.));
		sigil = max(cut_line(lobe-.16,.03),step(q.x+abs(q.y),.10));
	} else if (area == 3) {
		// Compass of the pilgrimage.
		float cardinal = min(q.x,abs(q.y));
		float point = max(q.x,abs(q.y)) + cardinal*3.46;
		sigil = max(cut_line(point-.58,.047),cut_line(r-.36,.018));
	} else {
		// Crown.
		float teeth = min(q.x*2.2-.41, (.43-q.x)*2.4-.30);
		float body = step(teeth,q.y)*step(q.y,.21)*step(q.x,.40-q.y*.14);
		sigil = max(body,cut_line(q.y-.31,.034)*step(q.x,.37));
		sigil *= step(.084,q.x+abs(q.y-.074));
	}
	return sigil;
}

vec3 court_inlay(vec3 clay, vec2 delta, int area, bool training, float stain, float grain) {
	float r = length(delta);
	float rim = training ? 2.80 : 3.06;
	if (r > rim+.28) {
		return clay;
	}
	vec2 wedge = abs(delta);
	float x = max(wedge.x,wedge.y);
	float y = min(wedge.x,wedge.y);
	float d = min(y,(x-y)*.707107);
	float gap = abs(r-rim);
	float wear = .76+.19*stain+.05*grain;
	vec3 metal = vec3(.80,.592,.322)*wear;
	vec3 ink = vec3(.242,.180,.156)*wear;
	vec3 jade = area == 4 ? vec3(.45,.156,.19) : vec3(.14,.342,.346);
	if (gap < .26) {
		float seam = cut_line(gap-.097,.012);
		// Outlined lozenges with a second, smaller stone at the half-step.
		float jewel = d + gap;
		float half_mark = abs(.382683*r-d) + gap;
		float tooth = abs(fract(d*10.+.5)-.5);
		float mark = step(tooth,.105)*step(.039,gap)*step(gap,.085);
		clay = mix(clay,ink,.36*step(gap,.088));
		clay = mix(clay,metal,(.83*seam+.63*mark)*step(.04,grain));
		clay = mix(clay,ink,.81*step(jewel,.196));
		clay = mix(clay,metal,.92*max(step(jewel,.142),step(half_mark,.085)));
		clay = mix(clay,jade,.84*step(jewel,.084));
	} else if (r < .9) {
		float track = max(cut_line(r-.79,.013),cut_line(r-.717,.012));
		float icon = crest(delta,area,training);
		float band = step(r,.748)*step(.15,grain);
		clay = mix(clay,jade,.26*band);
		clay = mix(clay,ink,.43*track*wear);
		float inset = crest(delta + vec2(.013,-.022),area,training);
		clay = mix(clay,ink,.57*inset*wear);
		clay = mix(clay,metal,.75*icon*wear*step(.065,grain));
	}
	return clay;
}
