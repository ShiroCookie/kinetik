// Bars beside the lane that follow the music's spectrum. All bars are one draw call.
shader_type spatial;
render_mode unshaded;

uniform vec4 color_low : source_color;
uniform vec4 color_high : source_color;
uniform float levels[8];

varying float y01;
varying float level;

void vertex() {
	level = levels[INSTANCE_ID % 8];
	y01 = (VERTEX.y + 0.5) * level;
	VERTEX.y = y01 - 0.5;
}

void fragment() {
	float seg = smoothstep(0.12, 0.2, abs(fract(y01 * 16.0) - 0.5) * -1.0 + 0.5);
	float tip = smoothstep(level - 0.08, level, y01);
	vec3 c = mix(color_low.rgb, color_high.rgb, y01);
	ALBEDO = c * (0.08 + seg * (0.35 + y01 * 0.5 + tip * 0.6));
}
