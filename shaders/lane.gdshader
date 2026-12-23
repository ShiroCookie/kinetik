// The lane the targets travel on. Light bars run towards the player and reach
// the punching distance exactly on each beat.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;

uniform vec4 color : source_color;
uniform float half_width = 0.75;
uniform float beats = 0.0;       // song position in beats
uniform float beat_length = 4.0; // metres a target travels per beat
uniform float hit_z = -0.55;
uniform float bars = 0.0;        // 0 = off (menu)
uniform float pulse = 0.0;

varying vec3 world_pos;
varying float far;

// Falls off like exp(-x), but much cheaper.
float fall(float x) {
	float t = max(1.0 - x * 0.25, 0.0);
	t *= t;
	return t * t;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	far = exp(world_pos.z * 0.045) * smoothstep(-0.9, -2.2, world_pos.z);
}

void fragment() {
	float ax = abs(world_pos.x) / half_width;
	float px = max(fwidth(world_pos.x) / half_width, 0.00001);
	float on_lane = clamp((1.0 - ax) / px + 0.5, 0.0, 1.0);
	// Never thinner than a pixel, but fainter.
	float sharp = min(42.0, 1.6 / px);
	float edge = fall(abs(1.0 - ax) * sharp) * 1.5 * sharp / 42.0 + fall(abs(1.0 - ax) * 9.0) * 0.18;
	float k = (hit_z - world_pos.z) / beat_length + beats;
	float d = abs(fract(k + 0.5) - 0.5) * beat_length;
	float bar = fall(d * 9.0) * bars * on_lane;
	ALBEDO = color.rgb * (edge * (0.8 + pulse * 0.7) + bar * 0.35 + 0.03 * on_lane) * far;
}
