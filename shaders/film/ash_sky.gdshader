shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,shadows_disabled;
// Matte-painted dusk. The eclipse is a static screen-independent landmark in
// the sky above the gate, not a light flashing in the player's eyes.
float grit(vec2 p) {
	return fract(sin(dot(mod(p, vec2(239.0)), vec2(127.1, 311.7))) * 43758.5453);
}
float value_noise(vec2 p){
	vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(grit(i),grit(i+vec2(1.,0.)),f.x),mix(grit(i+vec2(0.,1.)),grit(i+1.),f.x),f.y);
}
void fragment(){
	vec3 d=normalize(vec3((UV.x-.5)*68.,(1.-UV.y)*22.-2.,-19.));
	float elevation=clamp(d.y + 0.04,0.,1.);
	vec2 p=vec2(atan(d.x,-d.z), d.y) * vec2(3.2,7.);
	float wisps=value_noise(p*1.6)*.52+value_noise(p*3.1)*.31+value_noise(p*5.7)*.17;
	vec3 horizon=mix(vec3(.24,.13,.14),vec3(.11,.12,.20),smoothstep(.20,.75,wisps));
	vec3 c=mix(horizon,vec3(.035,.045,.080),smoothstep(-.06,.42,elevation));
	c+=vec3(.042,.023,.019)*(wisps-.38)*exp(-4.*elevation);
	float dist=distance(d,normalize(vec3(.145,.53,-1.0)));
	float disk=1.-smoothstep(.048,.051,dist);
	float arc=1.-smoothstep(.0,.0036,abs(dist-.052));
	c+=vec3(.16,.075,.026)*exp(-15.*max(0.,dist-.052))*(1.-disk);
	c=mix(c,vec3(.025,.027,.049),disk);
	c+=vec3(.76,.44,.17)*arc;
	ALBEDO=c;
}
