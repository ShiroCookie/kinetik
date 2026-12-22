// The core of an orb: slow swirls with bright veins. +Z is the hit side.
shader_type spatial;
render_mode unshaded;

uniform vec4 color : source_color = vec4(0.22, 0.74, 0.97, 1.0);

varying vec3 p;

void vertex() {
	p = normalize(VERTEX);
}

void fragment() {
	vec3 q = p * 3.2;
	for (int i = 1; i < 4; i++) {
		float k = float(i);
		q += vec3(sin(q.y * k + TIME * 0.7 + 1.3 * k), sin(q.z * k + TIME * 0.5), sin(q.x * k - TIME * 0.6)) * (0.75 / k);
	}
	float v = 0.5 + 0.5 * sin(q.x + q.y * 1.3 + q.z * 0.7);
	float vein = pow(1.0 - abs(2.0 * v - 1.0), 5.0);
	float side = smoothstep(-0.25, 0.95, p.z);
	ALBEDO = color.rgb * (0.25 + 0.35 * v + 0.55 * side * side)
			+ mix(color.rgb, vec3(1.0), 0.5) * vein * (0.4 + 0.75 * side);
}
