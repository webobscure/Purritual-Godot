shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// One original committed polar surface. Small charged smoke at the actual
// reliquary tip; on the real Health release it becomes a momentary fractured
// surge over the existing locked fan. No extra light, projectile, trail node,
// world clocks or hit area. The outer footprint is identical to the old fan.
uniform float reach = 5.0;
uniform float half_angle = 0.471238898;
uniform bool released = false;
uniform bool reduced = false;
uniform vec3 muzzle_local = vec3(0.0, 0.72, 0.0);
uniform float charge : hint_range(0.0, 1.0) = 0.0;
uniform float after_release = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 moon_ink : source_color = vec4(0.14, 0.55, 0.49, 1.0);
uniform vec4 ivory_ink : source_color = vec4(0.80, 0.98, 0.89, 1.0);

void vertex() {
	float a = mix(-half_angle, half_angle, UV.x);
	float r = UV.y * reach;
	float h = 0.18 + 0.54 * exp(-4.5 * UV.y) + 0.06 * sin(3.14159265 * UV.y);
	vec3 floor_fan = vec3(-sin(a)*r,h,-cos(a)*r);
	if (!released) {
		// Tight smoke curls around the actual tip. No separated ring
		// floating ahead of the hood. Fully centred even as the arm moves.
		float t = UV.x * 6.28318531;
		float source_radius = reduced ? 0.19 : mix(0.095,0.225,charge);
		float v = UV.y*source_radius;
		VERTEX = muzzle_local + vec3(cos(t)*v,0.060*sin(t)*UV.y - 0.035*UV.y,sin(t)*v);
	} else {
		// Preserve the complete released fan in locked space. The thin
		// near filaments leave the sampled real crystal, joining the floor
		// geometry; no shift at all beyond the proximal bend.
		float bend = 1.0 - smoothstep(0.0,0.40,UV.y);
		VERTEX = floor_fan + (muzzle_local - vec3(0.0,0.72,0.0))*bend;
	}
}

float stroke(float d,float w,float s) {
	return 1.0 - smoothstep(w-s,w,abs(d));
}

void fragment() {
	float r = UV.y;
	float a = UV.x*2.0-1.0;
	float core = 0.0;
	float haze = 0.0;
	if (!released) {
		float theta = UV.x*6.28318531;
		float wind = reduced ? 0.0 : charge*0.9;
		// Three asymmetric wisps, connected to a dim central source.
		// Not a stamped UI circle or a separate damaging spell.
		float curl = 0.39+0.12*sin(theta*3.0+wind)+0.06*sin(theta*5.0-wind);
		float breaks = smoothstep(-0.2,0.20,sin(theta*2.0+1.1));
		float strand = stroke(r-curl,0.095,0.065)*breaks;
		float thread = stroke(r-0.60-0.10*sin(theta*2.0+wind),0.050,0.041)*(1.0-breaks)*0.46;
		core = max(strand,thread);
		core = max(core, (1.0-smoothstep(0.0,0.18,r))*0.56);
		haze = (1.0-smoothstep(0.22,0.90,r))*.45;
	} else {
		float life = reduced ? 0.0 : min(after_release,0.18);
		float edge = 1.0-smoothstep(0.83,1.0,abs(a));
		// Every ray is there on the single actual release. No travelling
		// front claims a delayed hit. Distal tendrils melt inward only as
		// an afterimage under the unchanged bounded 0.32 s release lifetime.
		// Irregular, tapered tongues with a dark translucent body and
		// narrow luminous ridges. Break the tips lengthwise, not an
		// engraved rim on a uniform ring. Stay inside the original fan.
		float wave = sin(6.7*a + sin(9.4*r + a*2.3)*0.46 + sin(19.2*r-a*8.1)*0.16);
		float fork = sin(9.5*a - 0.7 + sin(r*12.1+a)*0.36);
		float taper = mix(0.26,0.07,smoothstep(0.08,0.97,r));
		float root = 1.0-smoothstep(0.012,0.18,r);
		float dissolve = 0.84 + 0.09*sin(8.7*a+0.9) + 0.038*sin(22.5*a);
		float fringe = 1.0-smoothstep(dissolve-0.09,min(.995,dissolve+0.06),r);
		float split = 0.64+0.36*smoothstep(-0.25,0.4,sin(r*20.8+a*13.4));
		float pulse = 1.0-smoothstep(0.018,0.17,life);
		float ridge = stroke(wave,taper,max(0.035,taper*.53))*fringe*split;
		float tongue = stroke(wave,mix(0.62,0.31,r),0.18)*fringe;
		float branch = stroke(fork,0.17,0.085)*smoothstep(0.24,0.51,r)*fringe*.45;
		float fray = stroke(r-dissolve,0.038,0.023)*smoothstep(-0.1,0.5,sin(17.2*a+1.7));
		core = max(max(ridge*.91,branch)*pulse,max(root*.78,fray*.29))*edge;
		haze = max(tongue*split*.38*pulse,root*.50)*edge;
		haze = max(haze,stroke(wave,mix(.78,.45,r),.27)*fringe*.15*pulse*edge);
	}
	ALBEDO = mix(moon_ink.rgb,ivory_ink.rgb,clamp(core,0.0,1.0));
	ALPHA = clamp(max(core*.89,haze),0.0,1.0)*strength;
}
