// Soft light behind the big orb and a ring that fills up with the hits. Always
// faces the camera, see halo.gdshader.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 color : source_color;
uniform float strength = 0.4;
uniform float fill = 0.0;
uniform float ring = 1.0;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	// The radius of the orb is 1 here.
	vec2 q = (UV - 0.5) * 4.0;
	float r = length(q);
	float glow = max(0.0, 1.0 - r / 2.0);
	float aa = fwidth(r);
	float band = 1.0 - smoothstep(0.035 - aa, 0.035 + aa, abs(r - 1.4));
	float turn = fract(atan(q.x, -q.y) / TAU + 1.0);
	float done = step(turn, fill);
	ALBEDO = color.rgb * (glow * glow * strength + band * ring * mix(0.18, 1.1, done));
}
