shader_type canvas_item;
render_mode unshaded;
uniform float curtain:hint_range(0.,1.)=1.;
void fragment() {
	vec3 c=texture(TEXTURE,UV).rgb;
	vec2 p=(UV-.5)*vec2(1.05,1.);
	float vignette=1.-.24*smoothstep(.22,.69,length(p));
	COLOR=vec4(c*vignette*curtain,1.);
}
