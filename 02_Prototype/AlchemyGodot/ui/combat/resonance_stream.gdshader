shader_type canvas_item;
render_mode unshaded;

uniform sampler2D beam : source_color, repeat_disable, filter_nearest;
uniform vec4 source_tint : source_color = vec4(1.0);
uniform float clock = 0.0;
uniform float charge = 0.0;
uniform float lane = 0.0;
uniform float highlight = 0.0;
uniform float lift = 0.0;
uniform float right_lift = 0.0;

void fragment() {
	float u = UV.x;
	float mid = sin(3.14159*u);
	float t = lane+u;
	float p = fract(clock*0.60)*5.0;
	float offset = (t-p)*3.75;
	float pulse = exp(-offset*offset);
	float y = (UV.y-0.5)*32.0 + mix(lift,right_lift,u);
	float filaments = 0.0;
	float sheath = 0.0;
	float spine = 0.0;
	for (int i=0; i<3; i++) {
		float s = float(i);
		float strand = mid*((3.0+s*1.35)*sin(u*(7.0+s*0.28)-clock*3.6+lane*1.7+s*1.55)+(s-1.0)*2.25);
		if (i==1) { spine = strand; }
		float dist = abs(y-strand);
		float w = 0.22+0.14*s+0.18*pulse;
		float weight = i==1 ? 1.0 : 0.60+0.12*s;
		filaments = max(filaments,weight*(1.0-smoothstep(w,w+0.68,dist)));
		sheath = max(sheath,exp(-dist*0.50));
	}
	float f = 6.0+mod(floor(clock*12.0+lane*2.0),12.0);
	vec2 src = (vec2(mod(f,6.0), floor(f/6.0)) + vec2(u,clamp(0.5+y/24.0,0.001,0.999)))/vec2(6.0,4.0);
	vec4 pixel = texture(beam,src);
	// The PixelFX frame contributes luminance only. The next flask never contributes colour.
	float texture_light = pixel.a*dot(pixel.rgb,vec3(0.30,0.59,0.11))*(1.0-smoothstep(7.0,12.0,abs(y)));
	// A bright bolus overtakes a tapered, divided tail. Keep the coloured
	// sheath translucent so the pulse reads even against bright grass.
	float wake = clamp((p-t)/0.40,0.0,1.0);
	float radius = 4.0*smoothstep(0.0,0.18,wake)*(1.0-wake);
	float packet = smoothstep(0.0,0.035,wake)*(1.0-wake)
			*(1.0-smoothstep(radius*0.38,radius+0.7,abs(y-spine)));
	float alpha = max(0.14*sheath, max(filaments*(0.48+0.33*charge),texture_light*0.36));
	alpha = max(alpha,packet*(0.86+0.14*charge));
	float intensity = 0.50+0.57*filaments+0.58*packet+0.12*highlight;
	float peak = max(max(source_tint.r,source_tint.g),source_tint.b);
	COLOR = vec4(source_tint.rgb*min(intensity,1.0/max(peak,0.001)),clamp(alpha,0.0,1.0));
}
