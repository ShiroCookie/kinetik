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
varying vec3 from_eye;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Each eye sees its own reflection, so it lies as far away as the sun.
	from_eye = world_pos - (CAMERA_POSITION_WORLD + mat3(INV_VIEW_MATRIX) * EYE_OFFSET);
}

void fragment() {
	vec2 cell = abs(fract(world_pos.xz / spacing - 0.5) - 0.5) * spacing;
	vec2 fw = fwidth(world_pos.xz);
	// Thin lines fade instead of flickering once they get smaller than a pixel.
	vec2 w = max(vec2(line_width), fw);
	vec2 l = (1.0 - smoothstep(w - fw, w + fw, cell)) * clamp(line_width / fw * 1.5, 0.0, 1.0);
	float line = max(l.x, l.y);
	// Falls off like exp(-14x), but much cheaper.
	float g = max(1.0 - min(cell.x, cell.y) * 3.5, 0.0);
	g *= g;
	float glow = g * g * 0.10;
	float ring = 0.0;
	if (pulse > 0.02) {
		ring = exp(-abs(length(world_pos.xz) - (1.0 - pulse) * 14.0) * 1.2) * pulse;
	}

	vec3 v = from_eye;
	float streak = 0.0;
	// Only the strip ahead, further out it is invisible anyway.
	if (v.z < 0.0 && abs(v.x) < -v.z * 0.5) {
		float az = v.x / v.z;
		streak = exp(v.y * inversesqrt(dot(v, v)) * 4.5 - az * az * 22.0);
	}

	ALBEDO = base_color.rgb
			+ line_color.rgb * (line * (0.55 + pulse * 0.5) + glow * (1.0 + pulse) + ring * 0.25)
			+ sun_color.rgb * streak * 0.32;
}
