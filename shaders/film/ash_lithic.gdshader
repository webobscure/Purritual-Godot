shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform vec4 pigment:source_color=vec4(.15,.16,.20,1.);
varying vec3 wpos;
void vertex(){wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float pattern(vec2 x){
	vec2 i=floor(x);vec2 f=fract(x); f=f*f*(3.-2.*f);
	vec4 r=fract(sin(mod(dot(i,vec2(63.7,141.9))+vec4(0.,63.7,141.9,205.6),251.3))*16253.2);
	return mix(mix(r.x,r.y,f.x),mix(r.z,r.w,f.x),f.y);
}
void fragment(){
	vec2 p=vec2(wpos.x+.21*wpos.y,wpos.z+.9*wpos.y);
	float stone=pattern(p*2.7)*.6+pattern(p*6.8)*.26+pattern(p*18.2)*.14;
	float strata=smoothstep(.86,.99,sin(p.x*.8-p.y*1.9+pattern(p*.83)*8.));
	ALBEDO=pigment.rgb*(.64+.48*stone+.16*strata);
	ROUGHNESS=.88;
	SPECULAR=.16;
}
