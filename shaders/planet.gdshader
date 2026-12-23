// Planet with cloud bands and its ring (ring = true), lit by the sun ahead.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, blend_mix;

uniform vec4 color_a : source_color;
uniform vec4 color_b : source_color;
uniform bool ring = false;
uniform vec3 light = vec3(0.75, 0.25, -0.6);

varying vec3 n;
varying vec3 local;

void vertex() {
	n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local = VERTEX;
}

void fragment() {
	if (ring) {
		float r = length(local.xz) * 2.0;
		float px = fwidth(r);
		float body = clamp((r - 0.62) / px, 0.0, 1.0) * clamp((1.0 - r) / px, 0.0, 1.0);
		float bands = 0.55 + 0.3 * sin(r * 70.0) * clamp(1.0 - px * 20.0, 0.0, 1.0) + 0.15 * sin(r * 23.0);
		ALBEDO = mix(color_a.rgb, color_b.rgb, r) * bands;
		ALPHA = body * bands * 0.8;
	} else {
		float y = normalize(local).y;
		float wave = 0.03 * sin(atan(local.x, local.z) * 5.0 + y * 9.0);
		float bands = 0.5 + 0.5 * sin((y + wave) * 17.0) * (0.6 + 0.4 * sin(y * 41.0));
		float day = clamp(dot(n, normalize(light)) * 1.3 + 0.25, 0.0, 1.0);
		float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
		ALBEDO = mix(color_a.rgb, color_b.rgb, bands) * (0.05 + day * 0.7) + color_b.rgb * rim * (0.1 + day * 0.7);
		ALPHA = 1.0;
	}
}
