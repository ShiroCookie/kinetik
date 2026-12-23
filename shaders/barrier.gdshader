// Energy barrier: translucent, diagonal stripes that scroll, bright edges.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;

uniform vec4 color : source_color = vec4(0.98, 0.8, 0.08, 1.0);
uniform float density = 9.0;
uniform float speed = 1.5;
// One side only: this wave fills the whole view.
uniform float strength = 1.1;
// Half the box size, so edges can glow (BoxMesh UVs are an atlas).
uniform vec3 half_size = vec3(1.5, 0.08, 0.12);

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float stripes = smoothstep(0.35, 0.5, abs(fract((local_pos.x + local_pos.y) * density + TIME * speed) - 0.5));
	vec2 to_edge = half_size.xy - abs(local_pos.xy);
	float edge = 1.0 - smoothstep(0.0, 0.025, min(to_edge.x, to_edge.y));
	ALBEDO = color.rgb * (0.18 + stripes * 0.35 + edge * 1.2) * strength;
}
