// C2 stylized eye. UV2 ("EyePlane", written by the C2 build) is the eye vertex projected onto
// the plane facing the gaze, up = world up, in eye radii (0.5 = centre). glTF flips V, hence
// the 1 - 2y. UV (the source sphere UV, 0 at the gaze centre in Godot) masks the back half.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 iris_color : source_color = vec4(0.55, 0.75, 0.2, 1.0);
uniform vec4 iris_inner : source_color = vec4(0.85, 0.9, 0.35, 1.0);
uniform vec4 ring_color : source_color = vec4(0.06, 0.05, 0.04, 1.0);
uniform vec4 sclera_color : source_color = vec4(0.80, 0.78, 0.72, 1.0);
uniform vec4 pupil_color : source_color = vec4(0.02, 0.02, 0.025, 1.0);
uniform float iris_radius = 0.62;       // eye radii
uniform float pupil_radius = 0.24;
uniform float pupil_slit = 0.0;          // 0 round .. 1 vertical slit
uniform float highlight = 0.8;
uniform float glow = 0.0;
// Visible only on grounded adult feline style, legacy eyes are preserved.
uniform bool natural_iris = false;

uniform float unbinding_alpha : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec2 p = vec2(UV2.x * 2.0 - 1.0, 1.0 - 2.0 * UV2.y);
	float front = 1.0 - smoothstep(0.45, 0.55, UV.y);
	float r = length(p);
	vec2 sp = vec2(p.x / mix(1.0, 0.3, pupil_slit), p.y / mix(1.0, 1.25, pupil_slit));
	float pupil = (1.0 - smoothstep(pupil_radius - 0.03, pupil_radius + 0.03, length(sp))) * front;
	float iris = (1.0 - smoothstep(iris_radius - 0.03, iris_radius + 0.03, r)) * front;
	float ring = smoothstep(iris_radius - 0.12, iris_radius - 0.02, r);
	vec3 irisc = mix(iris_inner.rgb, iris_color.rgb, smoothstep(0.0, iris_radius, r));
	irisc = mix(irisc, ring_color.rgb, ring * 0.85);
	if (natural_iris) {
		float angle = atan(p.y, p.x);
		// Subtle radial iris fibres, suppressed when the projected eye is a
		// tiny pixel cluster. No temporal sparkle/eye animation is introduced.
		float detail_fade = 1.0 - smoothstep(0.012, 0.075, length(fwidth(p)));
		float fibres = sin(39.0 * angle + 5.0 * sin(7.0 * angle) + 10.0 * r)
			* sin(22.0 * angle - 7.0 * r);
		irisc *= 1.0 + fibres * 0.10 * detail_fade;
	}
	vec3 c = mix(sclera_color.rgb, irisc, iris);
	c = mix(c, pupil_color.rgb, pupil);
	float hl = (1.0 - smoothstep(0.08, 0.13, length(p - vec2(0.22, 0.26)))) * front;
	ALBEDO = c;
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
	EMISSION = irisc * glow * iris * (1.0 - pupil) + vec3(hl * highlight);
	ALPHA = unbinding_alpha;
}
