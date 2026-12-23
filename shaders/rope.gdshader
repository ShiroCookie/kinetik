// The rope to weave under: a ribbon that always faces the camera, with a striped
// core and soft light around it. It fades out right in front of the face and far
// away. The mesh comes from weave.gd: UV.x = across, UV.y = metres from the player.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 color : source_color = vec4(0.98, 0.8, 0.08, 1.0);
uniform vec4 good : source_color = vec4(0.29, 0.87, 0.5, 1.0);
uniform vec4 bad : source_color = vec4(1.0, 0.25, 0.25, 1.0);
uniform float mood = 0.0; // 1 = just passed under it, -1 = just touched it
uniform float travel = 0.0; // metres the rope has moved
uniform float from = 0.0; // where it begins and ends, metres from the player
uniform float to = 18.0;

varying float d;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);
	vec3 view = INV_VIEW_MATRIX[3].xyz - at;
	vec3 side = cross(axis, view);
	at += side / max(length(side), 0.001) * UV.x * 0.085 * length(MODEL_MATRIX[0].xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	d = UV.y;
}

void fragment() {
	float x = abs(UV.x);
	float px = fwidth(UV.x);
	// Thinner than a pixel it gets fainter instead of breaking up.
	float line = (1.0 - smoothstep(0.24 - px, 0.24 + px, x)) * min(1.0, 0.5 / max(px, 0.0001));
	float glow = pow(max(0.0, 1.0 - x), 2.5) * 0.55;
	// Twisted stripes. Far away they melt into one colour.
	float turns = (d + travel) * 5.0 + UV.x * 1.6;
	float w = fwidth(turns);
	float stripe = mix(smoothstep(0.25 - w, 0.25 + w, abs(fract(turns) - 0.5)), 0.5, smoothstep(0.25, 0.6, w));
	vec3 c = mix(color.rgb, mood > 0.0 ? good.rgb : bad.rgb, min(abs(mood) * 1.5, 1.0));
	// Darker towards the edges, so it looks round.
	vec3 rope = mix(c * 0.62, mix(c, vec3(1.0), 0.5), stripe) * (1.15 - 0.45 * x * x * 17.0);
	float seen = smoothstep(0.45, 1.1, d) * (1.0 - smoothstep(12.0, 17.0, d)) * smoothstep(from, from + 0.4, d) * (1.0 - smoothstep(to - 0.4, to, d));
	ALBEDO = (rope * line + c * glow * (1.0 - line)) * seen;
	ALPHA = line * seen;
}
