shader_type spatial;
render_mode unshaded;
uniform vec4 ink : source_color;
uniform float intact = 1.;
varying vec3 at;
void vertex() { at=VERTEX; }
float line(float r,float s,float width) { return 1.-smoothstep(width,width+.007,abs(r-s)); }
void fragment() {
	vec2 p=at.xz;
	float d=length(p);
	float a=atan(p.y,p.x);
	float grain=.52+.19*sin(p.x*53.+sin(p.y*9.))+.18*sin(p.y*71.+p.x*7.);
	float center=exp(-d*d*.50);
	float bars = smoothstep(.91,.989,cos(a*28.))*smoothstep(1.02,1.06,d)*(1.-smoothstep(1.14,1.19,d));
	float carving=line(d,1.20,.005)+line(d,1.02,.007)+line(d,1.32,.004)+bars*.68;
	float spokes=pow(max(0.,cos(a*6.)),160.)*smoothstep(.76,.80,d)*(1.-smoothstep(1.,1.02,d));
	float foot=1.-.53*exp(-dot(p*vec2(4.,2.2),p*vec2(4.,2.2)));
	ALBEDO=(vec3(.051,.061,.075)+center*vec3(.042,.041,.039)+.012*grain)*foot +ink.rgb*(carving+spokes)*(.08+.45*intact);
}
