// Glove: soft wrap light from above plus a neon rim.
shader_type spatial;
render_mode unshaded;

uniform vec4 color : source_color;
uniform float rim_energy = 1.4;
uniform float charge = 0.0; // 0..1, rises with the combo

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 up = (VIEW_MATRIX * vec4(0.2, 0.95, 0.25, 0.0)).xyz;
	float light = dot(n, up) * 0.5 + 0.5;
	float spec = pow(max(dot(n, normalize(up + VIEW)), 0.0), 40.0);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = color.rgb * (0.10 + light * light * 0.62) + vec3(spec * 0.35)
			+ mix(color.rgb, vec3(1.0), 0.2) * rim * (rim_energy + charge * 2.0);
}
