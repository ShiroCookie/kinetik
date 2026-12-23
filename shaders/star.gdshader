// Stars: soft dots that are never smaller than about two pixels. Smaller ones
// get fainter instead of flickering when the head moves.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);

varying flat float light;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 view_pos = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Diameter in pixels.
	float per_metre = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / max(length(view_pos), 1.0);
	float real = s * abs(per_metre);
	float wide = max(real * 1.6, 2.5);
	light = min(6.0 * real * real / (wide * wide), 1.6);
	float grow = s * wide / max(real, 0.0001);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * grow, INV_VIEW_MATRIX[1] * grow, INV_VIEW_MATRIX[2] * grow, MODEL_MATRIX[3]);
}

void fragment() {
	float g = max(0.0, 1.0 - length(UV - 0.5) * 2.0);
	ALBEDO = color.rgb * g * g * light;
}
