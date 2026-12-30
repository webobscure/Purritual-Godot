shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// A Sphynx is not covered in the common rig's short fur: use the same
// nose/ear UV registration, but no fur grain channel or rim highlight.
uniform sampler2D face : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D folds : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 skin : source_color;
uniform float unbinding_alpha : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec3 d=texture(face,UV).rgb;
	vec3 f=texture(folds,UV).rgb;
	vec3 shade=skin.rgb*mix(1.02,.73,f.r);
	shade=mix(shade,vec3(.39,.21,.19),d.g*.50);
	shade=mix(shade,vec3(.19,.11,.11),d.r*.90);
	ALBEDO=shade;
	ROUGHNESS=.79;
	SPECULAR=.26;
	ALPHA = unbinding_alpha;
}
