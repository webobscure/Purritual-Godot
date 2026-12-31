shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 ember : source_color;
uniform vec3 enamel : source_color;
uniform vec3 trim : source_color;
uniform sampler2D ornament : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform float charge = 0.0;
uniform float sight = 1.0;
uniform float hit = 0.0;
uniform float erosion = 0.0;
uniform float rune_power = 1.0;
uniform vec3 cut = vec3(0.0);
varying vec3 stone;

void vertex() {
	stone = VERTEX;
	// Keep the full UV for wear and horn growth lines. The three
	// engraving zones have padding to stop the borders bleeding.
	float v = mix(.027, .973, UV.y);
	UV2 = vec2(UV.x, COLOR.a < .375 ? .75 + v*.25 :
		(COLOR.a < .625 ? v*.5 : .5 + v*.25));
}

void fragment() {
	float grain = sin(dot(stone, vec3(9.0, 14.0, -6.0)) + 1.8*sin(12.0*stone.z+stone.x*5.0));
	float fracture = .5 + .24*grain + .25*sin(stone.y*6.0 + stone.z*5.0 + 1.4*sin(stone.x*6.0));
	if (erosion > fracture) discard;
	float fissure = 0.0;
	if (cut.x != 0.0) {
		float split = dot(cut, vec3(stone.xy, 1.0)) + .065 * cut.x * grain;
		if (split < 0.0) discard;
		fissure = 1.0 - smoothstep(.008,.066,split);
	}
	vec3 pattern = texture(ornament, UV2).rgb;
	vec3 marks = texture(wear, UV * vec2(2., 1.) + .27*stone.xy).rgb;
	float plate = step(.125, COLOR.a);
	float band = step(.875, COLOR.a);
	float horn = step(.625, COLOR.a) - band;
	float fluting = plate - step(.375, COLOR.a);
	float ivory = COLOR.b;
	float hide = step(.06,COLOR.a) - plate;
	float iris = step(.02,COLOR.a) - step(.06,COLOR.a);
	float edge = pow(1.0-clamp(dot(NORMAL,VIEW),0.,1.), 3.0);
	float stain = smoothstep(.2, .8, marks.r);
	float relief = mix(1., .24 + 1.35*pattern.r, plate - band);
	float brass = max(band, pattern.g * plate * (1.-.78*fluting));
	brass *= .68 + .32*smoothstep(.22, .39, marks.b);
	float groove = UV.y*90. + 2.4*grain + marks.r*4.;
	float growth = cos(groove) * (1.-smoothstep(.8, 3.1, fwidth(groove)));
	float veins = sin(UV.x*125.66 + grain*1.6);
	// Scorched steel, horn growth rings and stained bone.
	vec3 steel = mix(vec3(.023,.018,.032), vec3(.158,.157,.21), COLOR.r);
	vec3 base = mix(steel, enamel, plate*(.50 - .24*fluting - .14*horn));
	base *= (.54 + .65*stain + marks.g*.87 + .067*grain) * relief;
	base *= 1. + horn*(.14*growth + .45*UV.y);
	// Overlapping dark scales on the flexible joints and under the cuirass.
	vec2 cell = vec2(UV.x*18., UV.y*14.);
	float seam = abs(fract(cell.y - .23*cos(cell.x*6.28318)) - .5);
	float scale_line = smoothstep(.29,.49,seam)*(1.-smoothstep(.2,.8,fwidth(cell.y)));
	base += hide*(.065*enamel + .049*trim*scale_line);
	base *= 1. - .32 * fluting - .17 * horn;
	base = mix(base, trim*(.32 + .46*stain + .24*marks.g), brass);
	vec3 bone = mix(vec3(.106,.06,.045),vec3(.61,.51,.406),smoothstep(.0,.8,UV.y));
	base = mix(base, bone*(.81 + .16*stain + .05*veins), ivory);

	// Carbon in the cuts, a worn bevel at the exposed steel edges.
	float facet = abs(fract(UV.x*10.+.5)-.5);
	float ridge = (1.-smoothstep(.0,.075,facet))*(1.-smoothstep(.3,1.,fwidth(UV.x)*10.));
	base += plate * vec3(.22,.21,.20)*ridge*stain;
	base *= .79+.21*smoothstep(.04,.44,marks.b);
	ALBEDO = base;
	vec3 plane = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL = normalize(mix(NORMAL,plane*sign(dot(plane,NORMAL)),plate*.34));
	ROUGHNESS = clamp(.82 - .11*plate - .15*brass + .20*(marks.b-.5) + .09*horn, .32,.9);
	METALLIC = .05 + .20*plate + .36*brass;
	SPECULAR = .17;
	float burning = step(.001,erosion)*(1.0-smoothstep(0.0,.07,fracture-erosion));
	float inlay = (plate-band) * pattern.b * (1.-.64*fluting);
	float core = 1.-smoothstep(.08,.51,abs(UV.y-.5));
	float light = COLOR.g*COLOR.g*(.29+.47*core+.99*charge) + inlay*(.15+.58*charge);
	EMISSION = vec3(.32,.23,.18)*hit + ember*rune_power*(light + .047*edge + burning*.94 + fissure*1.65);
	float pixel_width = fwidth(UV.x);
	if (iris > .5) {
		// Dark sclera, radial fibres and a slit that contracts under load.
		vec2 p = (UV-.5)*2.;
		p.x *= abs(stone.x) < .13 ? .61 : 1.95;
		float r = length(p);
		float fibers = sin(atan(p.y,p.x+.0001)*33. + 4.*r + marks.r*3.);
		float slit = abs(p.x) + .21*p.y*p.y;
		float w = .20-.103*charge;
		// Retain the glint when the slit becomes subpixel in play.
		float distant = smoothstep(.05,.2,pixel_width);
		float pupil = mix(smoothstep(w-.035,w+.035,slit),.84,distant);
		float limbus = 1.-smoothstep(.69,.94,r);
		float fire = (.69+.13*fibers+.95*charge)*limbus + .63*exp(-14.*abs(slit-w));
		float glint = 1.-smoothstep(.024,.092,length(p-vec2(.24,.24)));
		ALBEDO = vec3(.005,.002,.009);
		ROUGHNESS = .25;
		EMISSION = sight*(ember*(fire*pupil+(.075+.52*distant)*limbus) + vec3(.82,.64,.5)*glint);
	}
}
