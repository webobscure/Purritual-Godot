shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// A moonlit engraving rather than a solid painted cone: the space between the
// marks stays transparent, leaving enemy tells and silhouettes legible.
// All time is supplied by the pausable view (never the shader TIME builtin).
uniform float reach = 5.0;
uniform float half_angle = 0.471238898;
uniform bool released = false;
uniform vec3 muzzle_local = vec3(0.0, 0.72, 0.0);
uniform float charge : hint_range(0.0, 1.0) = 0.0;
uniform float after_release = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 moon_ink : source_color = vec4(0.32, 0.84, 0.81, 1.0);
uniform vec4 ivory_ink : source_color = vec4(0.94, 1.00, 0.92, 1.0);

void vertex() {
	float a = mix(-half_angle, half_angle, UV.x);
	float r = UV.y * reach;
	float h = 0.18 + 0.54 * exp(-4.5 * UV.y) + 0.06 * sin(3.14159265 * UV.y);
	vec3 floor_fan = vec3(-sin(a) * r, h, -cos(a) * r);
	if (!released) {
		// Inscribe a compact arc immediately ahead of the actual crystal/cuff.
		VERTEX = muzzle_local + vec3(floor_fan.x * 0.60, -0.035 * UV.y, floor_fan.z * 0.28);
	} else {
		// Only the near end comes from the prop. The outer marks still describe
		// the original, locked damage fan even when the caster moved or turned.
		float bend = 1.0 - smoothstep(0.0, 0.52, UV.y);
		VERTEX = floor_fan + (muzzle_local - vec3(0.0, 0.72, 0.0)) * bend;
	}
}

float stroke(float d, float outer_width, float softness) {
	return 1.0 - smoothstep(outer_width - softness, outer_width, abs(d));
}

float diamond(float a, float r, float center_r) {
	// Six small engraved lozenges linked by breaks in the rim, not text or a decal.
	float cell = abs(fract((a + 1.0) * 3.0) - 0.5);
	float shape = cell / 0.27 + abs(r - center_r) / 0.030;
	return 1.0 - smoothstep(0.80, 1.0, shape);
}

void fragment() {
	float r = UV.y;
	float a = UV.x * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.86, 1.0, abs(a));
	float dash = smoothstep(0.18, 0.32, abs(cos(a * 9.42477796)));
	float core = 0.0;
	float halo = 0.0;
	if (!released) {
		// Compact seal in the caster's reach; it waits here however long the game
		// holds the windup, and cannot turn into a damaging-looking fan by itself.
		float ring = mix(0.115, 0.245, charge);
		float near_ring = ring - 0.055;
		core = max(stroke(r - ring, 0.023, 0.008) * dash,
			stroke(r - near_ring, 0.015, 0.006) * 0.66);
		core = max(core, diamond(a, r, ring + 0.029) * 0.85);
		halo = stroke(r - ring, 0.036, 0.030) * 0.52;
		halo = max(halo, stroke(r - near_ring, 0.022, 0.016) * 0.25);
	} else {
		// Rays reach down the committed fan immediately on the real release; the
		// fractured seal then ripples outward and leaves one soft echo behind.
		float lead = mix(0.63, 0.961, smoothstep(0.0, 0.105, after_release));
		float wave = r - lead + 0.013 * cos(a * 8.0);
		float echo = r - lead + 0.185 + 0.016 * sin(a * 6.0);
		float rays = sin((a + 0.025 * sin(r * 10.0)) * 5.50);
		float ray_envelope = smoothstep(0.0, 0.045, r) * (1.0 - smoothstep(0.87, 0.99, r));
		float ray_power = 1.0 - smoothstep(0.025, 0.155, after_release);
		core = max(stroke(wave, 0.019, 0.006) * dash,
			stroke(echo, 0.012, 0.005) * 0.60);
		core = max(core, diamond(a, r, lead - 0.075) * 0.95);
		core = max(core, stroke(rays, 0.16, 0.09) * ray_envelope * ray_power * 0.82);
		halo = max(stroke(wave, 0.051, 0.041) * 0.56,
			stroke(echo, 0.039, 0.031) * 0.34);
		halo = max(halo, stroke(rays, 0.36, 0.22) * ray_envelope * ray_power * 0.48);
	}
	float alpha = max(core * 0.94, halo) * edge * strength;
	ALBEDO = mix(moon_ink.rgb, ivory_ink.rgb, clamp(core, 0.0, 1.0));
	ALPHA = alpha;
}
