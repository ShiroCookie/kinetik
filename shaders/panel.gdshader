// Dark glass panel with rounded corners and a thin glowing border.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 color : source_color;
uniform vec2 half_size = vec2(0.5, 0.3);
uniform float radius = 0.06;
// How strongly the panel is filled with its colour (selected buttons).
uniform float fill = 0.0;

void fragment() {
	vec2 p = abs((UV - 0.5) * 2.0 * half_size) - half_size + radius;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - radius;
	float aa = fwidth(d);
	float inside = 1.0 - smoothstep(-aa, 0.0, d);
	float border = inside * smoothstep(-0.012 - aa, -0.012, d);
	ALBEDO = mix(vec3(0.012, 0.012, 0.035) + color.rgb * (0.05 * (1.0 - UV.y) + fill * 0.6), color.rgb, border);
	ALPHA = inside * mix(0.93, 0.98, border);
}
