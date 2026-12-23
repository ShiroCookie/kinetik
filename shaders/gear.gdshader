// Gloves, orbs and gates: leather, rubber, cloth, metal or glowing parts.
// The light is faked, because the arena has no real light sources: a soft key
// light from above behind the player, a highlight, a neon rim and, for metal, a
// simple reflection of sky and horizon.
shader_type spatial;
render_mode unshaded;

uniform vec4 color : source_color = vec4(1.0);
uniform float gloss = 0.5; // 0 = cloth, 1 = polished
uniform float metal = 0.0;
uniform float glow = 0.0; // above 0 the part shines by itself with this strength
uniform float rim = 0.6;
uniform float charge = 0.0; // 0..1, rises with the combo

void fragment() {
	if (glow > 0.0) {
		ALBEDO = color.rgb * glow * (1.0 + charge * 0.8);
	} else {
		vec3 n = normalize(NORMAL);
		vec3 key = normalize((VIEW_MATRIX * vec4(-0.35, 0.8, 0.5, 0.0)).xyz);
		float light = dot(n, key) * 0.5 + 0.5;
		// The limit keeps outlines from sparkling, see orb.gdshader.
		float raw = dot(n, VIEW);
		float front = clamp(max(raw, fwidth(raw) * 0.5), 0.0, 1.0);
		float spec = pow(max(dot(n, normalize(key + VIEW)), 0.0), mix(6.0, 80.0, gloss)) * gloss;
		vec3 c = color.rgb * (0.10 + light * light * 0.62 + front * 0.20) * (1.0 - metal * 0.45);
		c += mix(vec3(0.6), color.rgb, metal * 0.7) * spec;
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
		vec3 room = mix(vec3(0.03, 0.03, 0.07), vec3(0.34, 0.38, 0.55), smoothstep(-0.2, 1.0, r.y));
		room += vec3(0.55, 0.28, 0.55) * exp(-r.y * r.y * 18.0);
		c += room * mix(vec3(0.8), color.rgb * 1.6, 0.6) * metal * gloss;
		c += mix(color.rgb, vec3(1.0), 0.2) * pow(1.0 - front, 3.0) * rim * (1.0 + charge * 1.5);
		ALBEDO = c;
	}
}
