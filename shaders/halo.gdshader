// Soft round light, always facing the camera. Cheap stand-in for bloom, which
// is switched off on the Steam Frame.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 color : source_color;
uniform float strength = 0.5;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	float g = max(0.0, 1.0 - length(UV - 0.5) * 2.0);
	ALBEDO = color.rgb * g * g * strength;
}
