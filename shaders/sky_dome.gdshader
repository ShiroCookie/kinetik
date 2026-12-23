// Inside of a big sphere: gradient sky, a striped retro sun straight ahead and
// a soft aurora. A mesh instead of a Godot sky, so no reflection map has to be
// rebuilt every frame.
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;

uniform vec4 top_color : source_color;
uniform vec4 horizon_color : source_color;
uniform vec4 sun_top : source_color;
uniform vec4 sun_bottom : source_color;
uniform float pulse = 0.0;
uniform bool aurora = true;

const float SUN_RADIUS = 0.23;
const float SUN_HEIGHT = 0.17;

varying vec3 dir_v;

void vertex() {
	dir_v = VERTEX;
}

void fragment() {
	vec3 d = normalize(dir_v);
	float up = max(d.y, 0.0);
	vec3 c = mix(horizon_color.rgb, top_color.rgb, 1.0 - exp(-up * 5.0));

	// Aurora: two slow curtains above the horizon.
	if (aurora && d.y > 0.0 && d.y < 0.8) {
		float wave = 0.33 + 0.06 * sin(d.x * 5.0 + TIME * 0.13) + 0.04 * sin(d.x * 11.0 - TIME * 0.21);
		float curtain = exp(-abs(d.y - wave) * 11.0) * (0.55 + 0.45 * sin(d.x * 23.0 + d.z * 9.0 + TIME * 0.3));
		c += mix(horizon_color.rgb, sun_bottom.rgb, 0.25) * curtain * 0.35;
	}

	if (d.z < 0.0) {
		vec2 p = vec2(d.x, d.y - SUN_HEIGHT) / SUN_RADIUS;
		float r = length(p);
		c += sun_bottom.rgb * exp(-r * 2.2) * (0.75 + pulse * 0.35);
		float aa = fwidth(r) * 1.5;
		float saa = fwidth(p.y) * 10.0;
		if (r < 1.0) {
			float disc = 1.0 - smoothstep(1.0 - aa, 1.0, r);
			// Gaps that get wider towards the bottom.
			float gap = clamp(0.12 - p.y * 0.5, 0.0, 0.62);
			float s = abs(fract(p.y * 5.0) - 0.5) * 2.0;
			float bars = p.y > 0.22 ? 1.0 : smoothstep(gap - saa, gap + saa, s);
			c = mix(c, mix(sun_bottom.rgb, sun_top.rgb, smoothstep(-0.7, 0.8, p.y)), disc * bars);
		}
	}
	// Dither: hides banding in the dark gradient, very visible in a headset.
	float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = c + (n - 0.5) / 160.0 * (0.2 + c);
}
