shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// Geometry is a real world-space mesh: surrounding geometry can occlude it.
// Vertex colors hold linear bone/gold/umber; an independent alpha drives the fade.
uniform float strength : hint_range(0.0, 1.0) = 1.0;

vec3 display_rgb(vec3 c) {
	return mix(12.92 * c, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? display_rgb(COLOR.rgb) : COLOR.rgb;
	ALPHA = COLOR.a * strength;
}
