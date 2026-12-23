// The shell of the big orb at the end of a block: chunks with glowing cracks
// between them. Every hit opens more cracks, in the end the chunks fly off.
// The mesh comes from finale.gd: UV = place inside a chunk, CUSTOM0 = middle of
// the chunk and a random number. +Z faces the player.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 left : source_color;
uniform vec4 right : source_color;
uniform vec4 hot : source_color;
uniform float clock = 0.0; // seconds, stands still while the game is paused
uniform float damage = 0.0; // 0..1
uniform float burst = -1.0; // seconds since the burst, below 0 = still whole
uniform vec4 impact = vec4(0.0, 0.0, 1.0, 0.0); // xyz: last hit, w: strength

varying vec3 p;
varying vec2 bary;
varying float open;

vec3 turn(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	vec3 mid = CUSTOM0.xyz;
	float rnd = CUSTOM0.w;
	p = normalize(VERTEX);
	bary = UV;
	open = smoothstep(rnd * 0.75, rnd * 0.75 + 0.25, damage);
	vec3 pos = VERTEX + mid * open * (0.03 + 0.05 * damage);
	if (burst >= 0.0) {
		// Sideways and away, never towards the player.
		vec3 dir = normalize(vec3(mid.xy * 1.3, min(mid.z, 0.1) - 0.35));
		float way = (6.0 + 9.0 * rnd) * (1.0 - exp(-2.6 * burst)) / 2.6;
		float size = 1.0 - smoothstep(0.35, 1.15, burst);
		vec3 axis = normalize(cross(mid, vec3(rnd - 0.5, 1.0 - rnd, 0.6)));
		pos = mid + turn(VERTEX - mid, axis, burst * (4.0 + 7.0 * rnd)) * size;
		pos += dir * way - vec3(0.0, 4.0, 0.0) * burst * burst;
	}
	VERTEX = pos;
}

void fragment() {
	float edge = min(min(bary.x, bary.y), 1.0 - bary.x - bary.y);
	float aa = fwidth(edge);
	float width = 0.012 + open * 0.05;
	float line = 1.0 - smoothstep(width - aa, width + aa, edge);
	float shine = exp(-edge * (26.0 - 16.0 * damage)) * open;
	vec3 color = mix(left.rgb, right.rgb, smoothstep(-0.55, 0.55, p.x));

	vec3 q = p * 3.0;
	for (int i = 1; i < 3; i++) {
		float k = float(i);
		q += vec3(sin(q.y * k + clock * 0.8), sin(q.z * k + clock * 0.6), sin(q.x * k - clock * 0.7)) * (0.7 / k);
	}
	float swirl = 0.5 + 0.5 * sin(q.x + q.y * 1.3 + q.z * 0.7);
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float rim = pow(1.0 - facing, 2.5);
	vec3 c = color * (0.12 + 0.2 * swirl + rim * 1.1 + damage * 0.25);
	c += hot.rgb * shine * 0.7;
	c = mix(c, mix(color * 0.7, hot.rgb * 1.5, max(open, 0.15)), line);
	float spot = exp(-dot(p - impact.xyz, p - impact.xyz) * 14.0) * impact.w;
	c += hot.rgb * spot * 0.7;
	// The inside of a flying chunk still glows.
	ALBEDO = FRONT_FACING ? c : hot.rgb * 0.8;
}
