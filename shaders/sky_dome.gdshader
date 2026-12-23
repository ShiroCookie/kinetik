// Inside of a big sphere: gradient sky, a striped retro sun straight ahead and
// a soft aurora. A mesh instead of a Godot sky, so no reflection map has to be
// rebuilt every frame.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 top_color : source_color;
uniform vec4 horizon_color : source_color;
uniform vec4 sun_top : source_color;
uniform vec4 sun_bottom : source_color;
uniform float pulse = 0.0;
uniform bool aurora = true;

const float SUN_RADIUS = 0.23;
const float SUN_HEIGHT = 0.17;

varying vec3 d;
varying vec3 soft;
varying float wave;

// Everything soft is worked out per vertex: the dome is fine enough and has far
// fewer vertices than the screen has pixels. That saves battery.
void vertex() {
	d = normalize(VERTEX);
	float up = max(d.y, 0.0);
	vec3 c = mix(horizon_color.rgb, top_color.rgb, 1.0 - exp(-up * 5.0));

	wave = 0.33 + 0.06 * sin(d.x * 5.0 + TIME * 0.13) + 0.04 * sin(d.x * 11.0 - TIME * 0.21);
	if (d.z < 0.0) {
		float r = length(vec2(d.x, d.y - SUN_HEIGHT)) / SUN_RADIUS;
		c += sun_bottom.rgb * exp(-r * 2.2) * (0.75 + pulse * 0.35);
	}
	soft = c;
}

void fragment() {
	vec3 c = soft;
	// Aurora: a slow curtain above the horizon. Too fine for the vertices.
	float t = 1.0 - abs(d.y - wave) * 2.75;
	if (aurora && t > 0.0) {
		t *= t;
		c += mix(horizon_color.rgb, sun_bottom.rgb, 0.25) * t * t * (0.193 + 0.158 * sin(d.x * 23.0 + d.z * 9.0 + TIME * 0.3));
	}
	vec2 p = vec2(d.x, d.y - SUN_HEIGHT) / SUN_RADIUS;
	float r2 = dot(p, p);
	float px = fwidth(p.y);
	if (r2 < 1.0 && d.z < 0.0) {
		float r = sqrt(r2);
		float saa = px * 10.0;
		float disc = clamp((1.0 - r) / (px * 1.5), 0.0, 1.0);
		// Gaps that get wider towards the bottom.
		float gap = clamp(0.12 - p.y * 0.5, 0.0, 0.62);
		float s = abs(fract(p.y * 5.0) - 0.5) * 2.0;
		float bars = p.y > 0.22 ? 1.0 : smoothstep(gap - saa, gap + saa, s);
		c = mix(c, mix(sun_bottom.rgb, sun_top.rgb, smoothstep(-0.7, 0.8, p.y)), disc * bars);
	}
	ALBEDO = c;
}
