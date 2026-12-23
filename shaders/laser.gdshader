// A row of laser beams on one quad. UV.y runs across the beams.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.2, 0.33, 1.0);
uniform float beams = 4.0;
// Height of one beam's band in metres, keeps all beams equally thick.
uniform float band = 0.12;

void fragment() {
	float d = abs(fract(UV.y * beams) - 0.5) * band;
	// Beams thinner than a pixel get wider and fainter instead of breaking up.
	float px = fwidth(UV.y) * beams * band;
	float core = (1.0 - smoothstep(0.004, 0.011 + px, d)) * min(1.0, 0.015 / max(px, 0.00001));
	float halo = pow(max(1.0 - d / (band * 0.5), 0.0), 2.4);
	float flicker = 1.0 + 0.15 * sin(UV.x * 60.0 - TIME * 30.0 + floor(UV.y * beams) * 2.0);
	ALBEDO = vec3(1.0) * core + color.rgb * halo * 1.1 * flicker;
}
