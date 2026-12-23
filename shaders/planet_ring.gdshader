// The ring of the planet: fine bands, a bit see-through.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

uniform vec4 color_a : source_color;
uniform vec4 color_b : source_color;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float r = length(local.xz) * 2.0;
	float px = fwidth(r);
	float body = clamp((r - 0.62) / px, 0.0, 1.0) * clamp((1.0 - r) / px, 0.0, 1.0);
	float bands = 0.55 + 0.3 * sin(r * 70.0) * clamp(1.0 - px * 20.0, 0.0, 1.0) + 0.15 * sin(r * 23.0);
	ALBEDO = mix(color_a.rgb, color_b.rgb, r) * bands;
	ALPHA = body * bands * 0.8;
}
