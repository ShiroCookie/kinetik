// Low-poly mountains: dark faces, glowing mesh lines, brighter towards the top.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 base_color : source_color = vec4(0.02, 0.015, 0.05, 1.0);
uniform vec4 line_color : source_color;
uniform float pulse = 0.0;

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	vec2 cell = abs(fract(UV - 0.5) - 0.5);
	vec2 fw = fwidth(UV);
	vec2 l = (1.0 - smoothstep(fw * 0.6, fw * 1.6, cell)) * clamp(0.12 / fw, 0.0, 1.0);
	float h = clamp(height / 12.0, 0.0, 1.0);
	ALBEDO = base_color.rgb + line_color.rgb * (max(l.x, l.y) * (0.25 + h * 0.9 + pulse * 0.25) + h * 0.10);
}
