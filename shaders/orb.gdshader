// Glowing orb: dark core, bright rim (fresnel). Optionally one half glows
// brightly (strike_dir, object space) to show where to hit it from.
shader_type spatial;
render_mode unshaded;

uniform vec4 color : source_color = vec4(0.22, 0.74, 0.97, 1.0);
uniform float core = 0.35;
uniform float rim_energy = 2.2;
uniform float rim_power = 2.2;
uniform vec3 strike_dir = vec3(0.0);
uniform float flash = 0.0;

varying vec3 obj_normal;

void vertex() {
	obj_normal = NORMAL;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);
	vec3 c = color.rgb * (core + rim * rim_energy);
	if (length(strike_dir) > 0.5) {
		// Half bright, half dark: readable at a glance, even far away.
		float side = smoothstep(-0.04, 0.04, dot(normalize(obj_normal), strike_dir));
		c = mix(c * 0.3, mix(color.rgb, vec3(1.0), 0.12) * 1.25, side);
	}
	ALBEDO = c + vec3(flash);
}
