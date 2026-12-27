// One coat for every variant and species: a zone mask (R ginger, G dark patch) and a handful of
// parameters. Matte like the game's Stylized materials; a soft lighter belly from the surface
// normal; rim light for edge readability; optional fresnel alpha for the Ghost.
uniform sampler2D coat_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
// Optional original anatomical pilot atlas (nose pigment, inner-ear pigment,
// fine static coat grain). UVs and existing calico/tabby masks are unchanged.
uniform bool feline_style = false;
uniform sampler2D feline_detail : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 nose_color : source_color = vec4(0.31, 0.22, 0.22, 1.0);
uniform vec4 inner_ear_color : source_color = vec4(0.55, 0.40, 0.38, 1.0);
uniform vec4 fur_color : source_color = vec4(0.93, 0.89, 0.82, 1.0);
uniform vec4 marking_color : source_color = vec4(0.86, 0.50, 0.22, 1.0);
uniform vec4 patch_color : source_color = vec4(0.18, 0.17, 0.19, 1.0);
uniform vec4 belly_color : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform float belly_amount : hint_range(0.0, 1.0) = 0.2;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.2;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.25;
uniform float rim_tint : hint_range(0.0, 1.0) = 0.4;
uniform vec4 glow_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_energy : hint_range(0.0, 2.0) = 0.0;
uniform float alpha_center : hint_range(0.0, 1.0) = 1.0;
uniform float alpha_edge : hint_range(0.0, 1.0) = 1.0;
uniform float solidity : hint_range(0.0, 1.0) = 1.0;
// Zones from the vertex colour "Zones" (R socks/paws, G muzzle, B chest). Only meshes that
// carry them (C2) should enable use_zones.
uniform bool use_zones = false;
uniform vec4 socks_color : source_color = vec4(1.0);
uniform float socks_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 muzzle_color : source_color = vec4(1.0);
uniform float muzzle_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 chest_color : source_color = vec4(1.0);
uniform float chest_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_normal;
varying vec3 zones;
void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	zones = use_zones ? COLOR.rgb : vec3(0.0);
}

void fragment() {
	vec3 m = texture(coat_mask, UV).rgb;
	vec3 c = mix(fur_color.rgb, marking_color.rgb, m.r);
	c = mix(c, patch_color.rgb, m.g);
	float under = smoothstep(0.1, -0.6, world_normal.y);            // faces looking down
	c = mix(c, belly_color.rgb, under * belly_amount * (1.0 - m.g));
	c = mix(c, chest_color.rgb, zones.b * chest_amount);
	c = mix(c, muzzle_color.rgb, zones.g * muzzle_amount);
	c = mix(c, socks_color.rgb, zones.r * socks_amount);
	float surface_roughness = roughness_value;
	if (feline_style) {
		vec3 detail = texture(feline_detail, UV).rgb;
		float grain = (detail.b - 0.5) * 2.0;
		// Fine mipmapped coat flecks, restrained enough not to shimmer at the
		// actual gameplay camera. Small nose/ear pigmentation follows the UVs.
		c *= 1.0 + grain * 0.16;
		c = mix(c, inner_ear_color.rgb, detail.g * 0.56);
		c = mix(c, nose_color.rgb, detail.r * 0.95);
		surface_roughness = clamp(roughness_value + grain * 0.055 - detail.r * 0.17, 0.40, 0.97);
	}
	ALBEDO = c;
	ROUGHNESS = surface_roughness;
	METALLIC = metallic_value;
	SPECULAR = specular_value;
	RIM = rim_amount;
	RIM_TINT = rim_tint;
	EMISSION = glow_color.rgb * glow_energy;
#ifdef COAT_ALPHA
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALPHA = mix(alpha_center, alpha_edge, fres) * mix(0.25, 1.0, solidity);
	EMISSION += glow_color.rgb * glow_energy * fres;
#endif
}
