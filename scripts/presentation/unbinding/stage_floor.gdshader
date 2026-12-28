shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform vec4 ink : source_color;
uniform float cat_present=0.;
uniform vec3 pad0;uniform vec3 pad1;uniform vec3 pad2;uniform vec3 pad3;
float contact(vec2 at_point,vec3 pad){
	vec2 v=(at_point-pad.xy)*vec2(23.,17.);
	return exp(-dot(v,v))*pad.z;
}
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
	// Separate contact pool for the restored C2. The bronze's shadow remains
	// at the same coordinate before, during and after the matching insert.
	vec2 shadow=(p-mix(vec2(.05,.0),vec2(.075,-.012),cat_present))*mix(vec2(2.6,1.8),vec2(5.9,3.8),cat_present);
	float foot=1.-.45*exp(-dot(shadow,shadow));
	vec2 seal=(p-vec2(-.618,-.29))*vec2(5.5,5.1);
	foot*=1.-.48*exp(-dot(seal,seal)*2.1);
	foot*=1.-cat_present*.79*max(max(contact(p,pad0),contact(p,pad1)),max(contact(p,pad2),contact(p,pad3)));
	float silt=.5+.5*sin(p.x*397.+p.y*179.+sin(p.y*83.)*1.6);
	ALBEDO=(vec3(.075,.090,.105)+center*vec3(.075,.069,.055)+.009*grain+.001*silt)*foot +ink.rgb*(carving+spokes)*(.11+.44*intact);
	ROUGHNESS=1.;
}
