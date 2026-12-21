// Polished dark floor with neon grid lines and the sun's reflection.
shader_type spatial;
render_mode unshaded;

uniform vec4 base_color : source_color = vec4(0.02, 0.02, 0.05, 1.0);
uniform vec4 line_color : source_color;
uniform vec4 sun_color : source_color;
uniform float spacing = 1.0;
uniform float line_width = 0.012;
// 0..1, set every frame from the music: lines flash on each beat.
uniform float pulse = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = abs(fract(world_pos.xz / spacing - 0.5) - 0.5) * spacing;
	vec2 fw = fwidth(world_pos.xz);
	// Thin lines fade instead of flickering once they get smaller than a pixel.
	vec2 w = max(vec2(line_width), fw);
	vec2 l = (1.0 - smoothstep(w - fw, w + fw, cell)) * clamp(line_width / fw * 1.5, 0.0, 1.0);
	float line = max(l.x, l.y);
	float glow = exp(-min(cell.x, cell.y) * 14.0) * 0.10;
	float ring = exp(-abs(length(world_pos.xz) - (1.0 - pulse) * 14.0) * 1.2) * pulse;

	vec3 v = normalize(world_pos - CAMERA_POSITION_WORLD);
	float az = v.x / max(-v.z, 0.05);
	float streak = v.z < 0.0 ? exp(-az * az * 22.0) * exp(v.y * 4.5) : 0.0;

	ALBEDO = base_color.rgb
			+ line_color.rgb * (line * (0.55 + pulse * 0.5) + glow * (1.0 + pulse) + ring * 0.25)
			+ sun_color.rgb * streak * 0.32;
}
