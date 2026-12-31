shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// A single batch per weapon. UV.x measures distance across a strip,
// UV.y selects its profile. Vertex red is heat and alpha is lifetime.
uniform vec3 rune : source_color;
uniform float gain = 1.0;

void fragment() {
	float x = UV.x;
	float d = abs(2.0*x-1.0);
	float heat = COLOR.r;
	float opacity = COLOR.a;
	vec3 ink = rune;
	if (UV.y < 0.5) {
		// Dark torn banks stay behind as the molten seam cools.
		float seam = 1.0-smoothstep(.15,.43,d);
		ink = mix(vec3(.016,.008,.021),rune,heat*(seam + .16*(1.0-d)));
		ink += vec3(.55,.29,.12)*heat*heat*(1.0-smoothstep(0.,.16,d));
		opacity *= 1.0-smoothstep(.73,1.,d);
	} else if (UV.y < 1.5) {
		// Blade edge, parallel filament and a transparent inner skirt.
		float edge = 1.0-smoothstep(.005,.057,abs(x-.923));
		float filament = 1.0-smoothstep(.003,.019,abs(x-.754));
		ink = rune*(.55+.58*x) + vec3(.70,.27,.11)*edge;
		opacity *= (.44*x*x + .75*edge + .23*filament)*(1.0-smoothstep(.93,1.,x));
	} else if (UV.y < 2.5) {
		ink = rune*(.48+.65*heat) + vec3(.46)*heat*(1.0-smoothstep(.02,.24,d));
		opacity *= 1.0-smoothstep(.04,1.,d);
	} else {
		ink = mix(vec3(.045,.033,.062),rune,heat) + vec3(.28)*pow(heat,5.);
	}
	ALBEDO = ink;
	ALPHA = clamp(opacity*gain,0.,1.);
}
