// One coat for every variant and species: a zone mask (R ginger, G dark patch) and a handful of
// parameters. Matte like the game's Stylized materials; a soft lighter belly from the surface
// normal; rim light for edge readability; optional fresnel alpha for the Ghost.
uniform sampler2D coat_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
// Original natural feline UV atlas (nose/lip/follicle/lid pigment, inner ear,
// directional geometry-mapped coat grain). Existing UVs and calico/tabby
// masks are unchanged; extra boundary grain is visual-only.
uniform bool feline_style = false;
// Enabled only for the living Orange coat. Its blue channel is ventral
// pigment baked in rest-space; the pattern follows the skin through a roll.
uniform bool baked_undercoat = false;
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
	vec4 detail = vec4(0.0, 0.0, 0.5, 0.0);
	if (feline_style) {
		detail = texture(feline_detail, UV);
		// Individual pigment flecks soften hard fur patch transitions without
		// erasing recognizable tabby bars. Mipmaps filter this at game scale.
		float edge_noise = (detail.b - 0.5) * 0.62;
		vec2 texel = 1.0 / vec2(textureSize(coat_mask, 0));
		vec2 shift = texel * (1.8 + 1.3 * detail.b);
		vec2 soft = (texture(coat_mask, UV + vec2(shift.x,0.0)).rg
			+ texture(coat_mask, UV - vec2(shift.x,0.0)).rg
			+ texture(coat_mask, UV + vec2(0.0,shift.y)).rg
			+ texture(coat_mask, UV - vec2(0.0,shift.y)).rg) * 0.25;
		vec2 pigment = mix(m.rg, soft, 0.64);
		m.rg = clamp(pigment + edge_noise * 4.0 * pigment * (1.0 - pigment), vec2(0.0), vec2(1.0));
	}
	vec3 c = mix(fur_color.rgb, marking_color.rgb, m.r);
	c = mix(c, patch_color.rgb, m.g);
	float under = baked_undercoat ? m.b : smoothstep(0.1, -0.6, world_normal.y);
	c = mix(c, belly_color.rgb, under * belly_amount * (1.0 - m.g));
	c = mix(c, chest_color.rgb, zones.b * chest_amount);
	c = mix(c, muzzle_color.rgb, zones.g * muzzle_amount);
	c = mix(c, socks_color.rgb, zones.r * socks_amount);
	float surface_roughness = roughness_value;
	if (feline_style) {
		float grain = (detail.b - 0.5) * 2.0;
		// Fine mipmapped coat flecks, restrained enough not to shimmer at the
		// actual gameplay camera. Small nose/ear pigmentation follows the UVs.
		c *= 1.0 + grain * 0.23;
		c = mix(c, inner_ear_color.rgb, detail.g * 0.52);
		c = mix(c, nose_color.rgb, detail.r * 0.96);
		// Distinct dark lip/philtrum, follicle and skin-lid pigment. Alpha
		// channel is data only: never changes the coat's physical opacity.
		vec3 crease = mix(patch_color.rgb, vec3(0.065,0.043,0.034),0.66);
		c = mix(c, crease, detail.a * 0.76);
		surface_roughness = clamp(roughness_value + grain * 0.10 - detail.r * 0.17, 0.40, 0.97);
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
