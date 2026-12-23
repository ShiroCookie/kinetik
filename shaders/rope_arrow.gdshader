// An arrow that shows the way of the head under the rope, see weave.gd.
// UV: along the way 0..1, across -1..1. Light runs along it.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 color : source_color = vec4(0.29, 0.87, 0.5, 1.0);

varying float d;

void vertex() {
	d = -(VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	float run = fract(UV.x * 1.2 - TIME * 1.1);
	float edge = smoothstep(0.55 - fwidth(UV.y), 0.55 + fwidth(UV.y), abs(UV.y));
	ALBEDO = color.rgb * (0.55 + 0.75 * run * run) + vec3(0.35) * edge;
	ALPHA = smoothstep(0.5, 1.1, d) * (1.0 - smoothstep(13.0, 16.0, d));
}
