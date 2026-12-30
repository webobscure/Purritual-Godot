// World decoration: vertex-coloured, and see-through where it stands between the camera
// and the player.
//
// The camera never rotates, so a pine just south of the player can hide them completely
// (measured: 4 of 48 random spots in the forest and ruins). Rather than move the camera,
// the decoration gives way: inside a narrow tube from the camera to the player's chest,
// fragments are dithered out, densest on the line and fading to nothing at the tube's
// edge. Ground-level parts and anything behind the player are left alone.
shader_type spatial;

global uniform vec3 player_position;

uniform bool use_vertex_colour = true;
uniform vec3 albedo_colour = vec3(1.0);      // sRGB, used when use_vertex_colour is off
uniform float roughness_value = 0.92;
uniform float specular_value = 0.15;
uniform vec3 emission_colour = vec3(0.0);   // sRGB, as authored
uniform float emission_energy = 0.0;
uniform bool peat_shore = false;
uniform sampler2D soil_detail : repeat_enable, filter_linear_mipmap;
uniform float see_through_radius = 2.0;

varying vec3 world_position;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

const float BAYER[16] = float[16](
	0.0 / 16.0, 8.0 / 16.0, 2.0 / 16.0, 10.0 / 16.0,
	12.0 / 16.0, 4.0 / 16.0, 14.0 / 16.0, 6.0 / 16.0,
	3.0 / 16.0, 11.0 / 16.0, 1.0 / 16.0, 9.0 / 16.0,
	15.0 / 16.0, 7.0 / 16.0, 13.0 / 16.0, 5.0 / 16.0);

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 target = player_position + vec3(0.0, 0.9, 0.0);
	vec3 seg = target - eye;
	float t = clamp(dot(world_position - eye, seg) / max(dot(seg, seg), 1e-4), 0.0, 1.0);
	float d = length(world_position - (eye + seg * t));
	if (t < 0.96 && world_position.y > 0.35) {
		float keep = smoothstep(see_through_radius * 0.45, see_through_radius, d);
		ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
		// Fully remove the innermost cover; the old zero threshold kept one
		// opaque stipple per tile over the player. Preserve the outer silhouette.
		if (keep <= 0.001 || keep < BAYER[cell.y * 4 + cell.x]) {
			discard;
		}
	}
	vec3 authored_colour = use_vertex_colour ? COLOR.rgb : albedo_colour;
	if (peat_shore) {
		vec2 grain = texture(soil_detail,world_position.xz/8.0).gb;
		// Avoid a perfect cutout: warm grade of wet peat breaks up into real
		// earth grain at the edge, with no alpha-sorted shells or animation.
		if (COLOR.a < clamp((grain.y-0.31)*2.35,0.03,0.97)) { discard; }
		authored_colour *= 0.88+0.29*grain.x;
	}
	// Compatibility shades in sRGB; Forward+ / Mobile shade in linear.
	// These colours are authored in display sRGB, not linear energy.
	ALBEDO = OUTPUT_IS_SRGB ? authored_colour : srgb_to_linear(authored_colour);
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
	EMISSION = (OUTPUT_IS_SRGB ? emission_colour : srgb_to_linear(emission_colour)) * emission_energy;
}
