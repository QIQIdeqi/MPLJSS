// One projected ribbon per tether. Pixel coordinates stay isotropic under
// camera foreshortening. Endpoints are always constrained to the same sockets.
uniform vec4 timeline; // projected length, thickness multiplier, time, alpha
uniform float body_scale = 1.; // Changes the strand and its knots without drifting off their sockets.
uniform vec4 motion;   // bow, pluck amplitude, travelling pulse, independent wing
uniform vec4 style;    // variant, tension, return-trip phase, snap progress (-1 = intact)
uniform vec4 violet : source_color = vec4(.70,.37,1.,1.);
uniform vec4 rose : source_color = vec4(1.,.60,.86,1.);
uniform vec4 cyan : source_color = vec4(.37,.91,1.,1.);
uniform vec4 honey : source_color = vec4(1.,.58,.13,1.);

vec4 silk(vec2 uv) {
	float length_px = max(timeline.x,1.);
	float x = (floor(uv.x*length_px)+.5)/length_px;
	float y = floor((uv.y-.5)*96.)+.5;
	float time = timeline.z;
	float turn = sin(3.141593*x);
	int form = int(style.x);
	float load = style.y;
	bool broken = style.w>=0.;
	float kick = motion.y;
	float phase = motion.z;
	float arm = motion.w;
	float mid = turn * motion.x;
	vec3 hue = arm>0. ? cyan.rgb : violet.rgb;
	if(form==5){
		hue = mix(hue,rose.rgb,smoothstep(.3,.68,load));
		hue = mix(hue,honey.rgb,smoothstep(.65,.83,load));
	}
	if(broken){
		// Loose ends travel to their sockets in the first half, then rebound.
		float t = style.w;
		float segment = min(x,1.-x);
		float side = x<.5 ? -1. : 1.;
		float limit = .5*(1.-smoothstep(.0,.55,t))+.14*sin(3.141593*smoothstep(.45,1.,t));
		if(segment>limit || limit<.001) return vec4(0.);
		float p = segment/limit;
		mid += side*kick*sin(9.*p+8.*t)*p*sin(3.14159*t);
		phase = limit;
		x = segment;
	}else{
		// A travelling wave on launch dissipates into a still hanging thread.
		mid += turn*min(9.,.093*length_px)*sin(9.4*x-26.*time)*(1.-smoothstep(.01,.32,time));
		mid += turn*kick*sin(6.28*x+36.*time);
	}
	float distance_px = abs(y-mid);
	float phase_px = abs(x-phase)*length_px;
	float secondary = 100.;
	float width = 1.32*timeline.y;
	if(form==1){ // Broad luminous sash with a pair of selvedges.
		width = 2.15;
		secondary = abs(distance_px-6.*turn*body_scale);
		hue = mix(hue,rose.rgb,.5);
	}
	if(form==3 && arm==0.){
		float twist = 5.4*turn*sin(x*10.-time*10.);
		distance_px = abs(y-mid+twist);
		secondary = abs(y-mid-twist);
		if(secondary<distance_px) hue = cyan.rgb;
	}
	if(form==5){
		width += load*1.2;
		float direction = abs(x-.5);
		if(load>.65 && !broken){
			// Small darts travel out from the midpoint under load.
			float path = fract(direction*2.65-time*(.8+load*.95))-.5;
			float spine = path*length_px/2.65+distance_px;
			secondary = abs(spine)+max(0.,distance_px-9.*turn);
		}
	}
	if(form==7){
		// A twisted pair narrows as the two ends pull apart. The last
		// vibration is local to the breaking point, not the anchors.
		float neck = smoothstep(.29,.5,.5-abs(x-.5));
		float strain = smoothstep(.50,.98,load);
		hue = mix(violet.rgb,rose.rgb,.35+strain*.65);
		if(!broken){
			float tremor = neck*strain*2.8*sin(67.*time+28.*x);
			float twist = turn*(6.8-5.9*strain)*sin(16.*x+time*6.);
			float offset = y-mid-tremor;
			distance_px = abs(offset+twist);
			secondary = abs(offset-twist);
			if(secondary<distance_px) hue = mix(cyan.rgb,rose.rgb,strain);
			phase_px = abs(x-.5)*length_px;
			width += .55-strain*neck*.78;
		}
	}
	if(form==9 && kick>3.) width+=kick*.37;
	float near_line = min(distance_px,secondary);
	float edge = near_line-width*body_scale;
	float glow = 1.-smoothstep(.0,6.*body_scale,edge);
	vec3 c = hue;
	float a = glow*.34;
	if(edge<.65){ c = hue*.52; a = .80; }
	if(edge<.0){ c = hue; a = .99; }
	if(edge<-.56){ c = mix(hue,vec3(1.18),.79); a = 1.; }
	if(form==1 && distance_px<6.*turn*body_scale && edge>0.) a=.46;
	if(form==2 && !broken){
		// Three knots use the exact same trip values as their hit receipts.
		phase_px = 1000.;
		for(int i=0;i<3;i++){
			float p=clamp((style.z-.18)/(.82+float(i)),0.,1.);
			float pos=mix(.5-.225*float(i),1.,p*sqrt(p));
			if(p<1.) phase_px = min(phase_px,abs(x-pos)*length_px);
		}
	}
	float spark = phase_px + near_line*1.12;
	float size = (form==6 || form==2) ? 7.6 : 4.1;
	if(form==9) size = 6.6;
	if(form==7 && !broken) size = 4.0+load*(3.5+1.5*sin(25.*time));
	size *= body_scale;
	if(spark<size+5.){ a=max(a,.45); c=mix(c,rose.rgb,.34); }
	if(spark<size+1.7){ a=1.; c=hue; }
	if(spark<size){ a=1.; c=vec3(1.42); }
	if(spark<size*.55 && (form==6 || form==2)) c=honey.rgb;
	if(spark<size*.26) c=vec3(1.3);
	return vec4(c,a*timeline.w);
}
