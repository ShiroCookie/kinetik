// Wall with a cut-out figure: take this pose to fit through.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.2, 0.33, 1.0);
uniform vec4 safe : source_color = vec4(0.29, 0.87, 0.5, 1.0);
// head, chest, hip, left elbow, hand, knee, foot, right elbow, hand, knee, foot
uniform vec2 joints[11];
// Everything is drawn for a body of 1.75 m and scaled to the player.
uniform float body_scale = 1.0;
uniform vec2 half_size = vec2(1.6, 1.3);
uniform float fade = 1.0;
// Box around the figure plus the reach of its glow: xy = middle, zw = half size.
uniform vec4 bounds = vec4(0.0, 1.0, 9.0, 9.0);

varying vec2 pos;

void vertex() {
	pos = VERTEX.xy;
}

float limb(vec2 q, vec2 a, vec2 b, float r) {
	vec2 d = b - a;
	return length(q - a - d * clamp(dot(q - a, d) / max(dot(d, d), 0.0001), 0.0, 1.0)) - r;
}

float join(float a, float b) {
	float h = clamp(0.5 + 0.5 * (b - a) / 0.03, 0.0, 1.0);
	return mix(b, a, h) - 0.03 * h * (1.0 - h);
}

float figure(vec2 q) {
	vec2 chest = joints[1];
	vec2 hip = joints[2];
	float d = limb(q, joints[0], joints[0] - vec2(0.0, 0.03), 0.115);
	d = join(d, limb(q, joints[0], chest, 0.055));
	d = join(d, limb(q, chest - vec2(0.15, 0.0), chest + vec2(0.15, 0.0), 0.075));
	d = join(d, limb(q, chest - vec2(0.0, 0.08), hip, 0.145));
	for (int s = 0; s < 2; s++) {
		int i = 3 + s * 4;
		vec2 out_dir = vec2(s == 0 ? -1.0 : 1.0, 0.0);
		d = join(d, limb(q, chest + out_dir * 0.17, joints[i], 0.06));
		d = join(d, limb(q, joints[i], joints[i + 1], 0.055));
		d = join(d, length(q - joints[i + 1]) - 0.08);
		d = join(d, limb(q, hip + out_dir * 0.08, joints[i + 2], 0.085));
		d = join(d, limb(q, joints[i + 2], joints[i + 3], 0.068));
	}
	return d - 0.035;
}

void fragment() {
	vec2 q = pos / body_scale;
	vec2 fw = fwidth(pos);
	float px = max(fw.x, fw.y);
	float d = 1.0;
	// The figure is expensive, most of the wall is far away from it.
	vec2 out_of = abs(q - bounds.xy) - bounds.zw;
	if (max(out_of.x, out_of.y) < 0.0) {
		d = figure(q);
	}
	// Honeycomb.
	vec2 g = pos * 6.0;
	vec2 r = vec2(1.0, 1.732);
	vec2 a = mod(g, r) - r * 0.5;
	vec2 b = mod(g - r * 0.5, r) - r * 0.5;
	vec2 h = abs(dot(a, a) < dot(b, b) ? a : b);
	float comb = smoothstep(0.43 - px * 3.0, 0.49 + px * 3.0, max(h.x, dot(h, vec2(0.5, 0.866))));
	vec2 border = half_size - abs(pos - vec2(0.0, half_size.y));
	float edge = 1.0 - smoothstep(0.01, 0.035, min(border.x, border.y));
	float line = 1.0 - smoothstep(0.014, 0.026 + px, abs(d - 0.012));
	float halo = exp(-max(d, 0.0) * 16.0);
	vec3 c = mix(color.rgb * (0.42 + 0.65 * comb + edge), safe.rgb, clamp(line + halo * 0.55, 0.0, 1.0));
	float alpha = max(0.40 + 0.35 * comb + edge, max(line, halo * 0.5));
	if (d < 0.0) {
		alpha = line;
	}
	ALBEDO = c * (1.0 + line * 0.3);
	ALPHA = clamp(alpha, 0.0, 1.0) * fade;
}
