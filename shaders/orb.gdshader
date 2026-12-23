// Glowing orb for menu buttons: dark core, bright rim (fresnel).
shader_type spatial;
render_mode unshaded;

uniform vec4 color : source_color = vec4(0.22, 0.74, 0.97, 1.0);
uniform float core = 0.35;
uniform float rim_energy = 2.2;
uniform float rim_power = 2.2;

void fragment() {
	// Pixels half outside the shape get a normal that points away. Without the
	// lower limit they are the brightest ones and make the outline look jagged.
	float raw = dot(NORMAL, VIEW);
	float facing = clamp(max(raw, fwidth(raw) * 0.5), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);
	vec3 c = color.rgb * (core + rim * rim_energy);
	ALBEDO = c;
}
