shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 base_color : source_color = vec4(0.035, 0.05, 0.09, 1.0);
uniform vec4 line_color : source_color = vec4(0.22, 0.74, 0.97, 1.0);
uniform float spacing = 1.0;
uniform float line_width = 0.025;
uniform float fade = 0.07;
// 0..1, set every frame from the music: lines flash on each beat.
uniform float pulse = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = abs(fract(world_pos.xz / spacing - 0.5) - 0.5) * spacing;
	vec2 fw = fwidth(world_pos.xz);
	float lx = 1.0 - smoothstep(line_width - fw.x, line_width + fw.x, cell.x);
	float lz = 1.0 - smoothstep(line_width - fw.y, line_width + fw.y, cell.y);
	float line = max(lx, lz);
	float f = exp(-length(world_pos.xz) * fade);
	ALBEDO = mix(base_color.rgb, line_color.rgb * (1.0 + pulse * 1.2), line * f * (0.6 + pulse * 0.4));
}
