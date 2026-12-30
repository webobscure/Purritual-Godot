shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color;
uniform float age;

// Fold a point into one radial sector. X points outwards, Y across the ray.
vec2 sector(float radius, float angle, float count) {
	float step_angle = TAU / count;
	float a = mod(angle + 0.5 * step_angle, step_angle) - 0.5 * step_angle;
	return radius * vec2(cos(a), sin(a));
}

float stroke(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	return length(p - a - v * clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0));
}

float glyph(vec2 p, float number) {
	// Five marks in the alphabet of the guardians.
	p.y = abs(p.y);
	float stem = stroke(p, vec2(-.047,0.), vec2(.047,0.));
	float fork = stroke(p, vec2(-.014,0.), vec2(.029,.033));
	float gem = abs(abs(p.x) * .66 + p.y - .030) * .83;
	if (number < .5) return min(stem, fork);
	if (number < 1.5) return min(gem, length(p) - .005);
	if (number < 2.5) return min(stem, stroke(p, vec2(.044,0.), vec2(.005,.032)));
	if (number < 3.5) return min(fork, stroke(p, vec2(-.041,0.), vec2(-.003,.033)));
	return min(stem, gem);
}

void fragment() {
	vec2 p = (UV - .5) * 2.16;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float pixel = max(.001, fwidth(r) * .58);
	// A paired outer thread, an engraved band and five interlocking arcs.
	float d = min(abs(r - .950) - .005, abs(r - .979) - .0018);
	d = min(d, min(abs(r - .796) - .003, abs(r - .770) - .0016));
	vec2 ray = sector(r, a, 120.);
	d = min(d, stroke(ray, vec2(.988, 0.), vec2(1.005, 0.)) - .002);
	float phase = a - .16 * smoothstep(.10, 2.7, age);
	vec2 mark = sector(r, phase, 30.) - vec2(.873, 0.);
	float index = mod(floor(phase * 30. / TAU + .5), 5.);
	d = min(d, glyph(mark, index) - .005);
	d = min(d, length(sector(r, phase + PI / 30., 30.) - vec2(.873, 0.)) - .008);
	vec2 petal = sector(r, a + PI * .5, 5.);
	petal.y = abs(petal.y);
	float rosette = abs(length(petal - vec2(.334, -.230)) - .470);
	float lattice = min(rosette, abs(petal.x - .572));
	float knot = abs(abs(petal.x - .675) * .75 + petal.y - .056);
	d = min(d, min(knot - .004, max(lattice - .003, max(r - .766, .31 - r))));
	d = min(d, length(petal - vec2(.675, 0.)) - .018);
	// The witness eye is revealed between the paws as the guardian shrinks.
	float lid = abs(length(vec2(p.x, abs(p.y) + .158)) - .289);
	float pupil = length(p * vec2(3.9, 1.));
	d = min(d, min(abs(r - .300) - .004, min(lid - .005, pupil - .092)));
	// Draw out from the centre. Extinguish from the perimeter inwards.
	float wave = smoothstep(.01, .42, age) * 1.25 - .10;
	float dissolve = 1.16 - 1.41 * smoothstep(2.98, 4.12, age);
	float mask = (1. - smoothstep(wave - .16, wave, r)) * (1. - smoothstep(dissolve - .23, dissolve, r));
	float line = 1. - smoothstep(-pixel, pixel, d);
	float halo = .36 * exp(-max(d, 0.) * 71.) + .085 * (1. - smoothstep(.65, 1.06, r));
	float strength = 1.0 - .34 * smoothstep(1.20, 2.58, age);
	ALBEDO = mix(tint.rgb, vec3(1., .825, .46), line);
	ALPHA = mask * strength * min(1., halo + .85 * line);
}
