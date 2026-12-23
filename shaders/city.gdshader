// Skyscrapers: dark walls, lit windows and a neon line around the roof.
shader_type spatial;
render_mode unshaded;

uniform vec4 line_color : source_color;
uniform vec4 window_color : source_color;
uniform float pulse = 0.0;

varying vec3 pos;
varying flat vec3 face;
varying flat float roof;
varying flat float id;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	roof = (MODEL_MATRIX * vec4(VERTEX.x, 0.5, VERTEX.z, 1.0)).y;
	id = float(INSTANCE_ID);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	vec2 q = vec2(abs(face.x) > 0.5 ? pos.z : pos.x, pos.y) / vec2(0.9, 1.1);
	vec2 cell = floor(q);
	vec2 f = abs(fract(q) - 0.5);
	vec2 fw = fwidth(q);
	vec2 w = clamp((vec2(0.28, 0.32) - f) / max(fw, vec2(0.0001)) + 0.5, 0.0, 1.0);
	float r = hash(cell + round(id) * 7.0);
	float lit = step(0.62, r) * (0.35 + 0.65 * fract(r * 17.0));
	// Far away the windows melt into an even glow instead of flickering.
	float near = clamp(1.6 - max(fw.x, fw.y) * 2.0, 0.0, 1.0);
	float glow = mix(0.07, w.x * w.y * lit, near);
	float px = fwidth(pos.y);
	float top = clamp((0.16 - (roof - pos.y)) / max(px, 0.0001) + 0.5, 0.0, 1.0);
	vec3 c = line_color.rgb * 0.035 + mix(window_color.rgb, line_color.rgb, step(0.5, fract(r * 5.0))) * glow * 0.75;
	if (face.y > 0.5) {
		c = line_color.rgb * 0.06;
		top = 0.0;
	}
	ALBEDO = mix(c, line_color.rgb * (0.75 + pulse * 0.5), top);
}
