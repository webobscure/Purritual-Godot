shader_type spatial;
// A single opaque ground surface. UV packs forest/swamp influence, UV2 ruins/path.
// World mapping stays fixed as camera moves; mipmapped, one texture lookup.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 world_p;
void vertex() { world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec3 linear_from_srgb(vec3 c) {
	return mix(pow((c+0.055)/1.055,vec3(2.4)),c/12.92,lessThan(c,vec3(0.04045)));
}
void fragment() {
	vec3 d = texture(grain,world_p.xz/8.0).rgb - vec3(0.5);
	float road = clamp(UV2.y,0.0,1.0);
	float forest = clamp(UV.x,0.0,1.0);
	float marsh = clamp(UV.y,0.0,1.0);
	float dust = d.b*(1.0-forest-marsh)+d.r*forest+d.g*marsh;
	float detail = mix(dust,d.b,road);
	vec3 moss = vec3(-0.02,0.026,-0.022) * d.r * forest;
	vec3 leaf = vec3(0.049,0.018,-0.011) * max(0.0,-d.r*2.7) * forest;
	vec3 authored = clamp(COLOR.rgb * (1.0+1.06*detail) + (leaf+moss)*(1.0-road),vec3(0.),vec3(1.));
	ALBEDO = OUTPUT_IS_SRGB ? authored : linear_from_srgb(authored);
	// Silt catches a low sheen, not animated gleams or apparent hazards.
	ROUGHNESS = clamp(0.95 - (1.0-road)*marsh*(0.14+0.18*d.g),0.72,1.0);
	SPECULAR = 0.13;
}
