// The armoured target: dark steel plates around a glowing core, in one draw call.
// For what the mesh stores see power_target.gd. +Z is the hit side.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 color : source_color = vec4(0.22, 0.74, 0.97, 1.0);
uniform float burst = -1.0; // seconds since the hit, below 0 = still whole
uniform float force = 1.0; // how far the plates fly

varying float edge;
varying float core;
varying vec3 p;

vec3 turn(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	vec3 mid = CUSTOM0.xyz;
	float rnd = CUSTOM0.w;
	core = rnd < 0.0 ? 1.0 : 0.0;
	edge = UV.x;
	p = VERTEX;
	if (burst >= 0.0) {
		if (core > 0.5) {
			VERTEX = vec3(0.0);
		} else {
			// Sideways and away, never towards the player.
			vec3 dir = normalize(vec3(mid.xy * 1.2, min(mid.z, 0.1) - 0.9));
			float way = (8.0 + 9.0 * rnd) * (1.0 - exp(-2.6 * burst)) / 2.6 * (0.35 + 0.65 * force);
			float a = burst * (3.0 + 7.0 * rnd) * (0.4 + 0.6 * force);
			vec3 axis = normalize(cross(mid, vec3(rnd - 0.5, 1.0 - rnd, 0.6)));
			float size = 1.0 - smoothstep(0.2, 0.8, burst);
			VERTEX = mid + turn(VERTEX - mid, axis, a) * size + dir * way;
			NORMAL = turn(NORMAL, axis, a);
			// Falls down in the world, whichever way the target is turned.
			VERTEX += (transpose(mat3(MODEL_MATRIX)) * vec3(0.0, -1.0, 0.0)) / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz) * 1.2 * burst * burst;
		}
	}
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float raw = dot(n, VIEW);
	float front = clamp(max(raw, fwidth(raw) * 0.5), 0.0, 1.0);
	if (core > 0.5) {
		// Rings towards the middle of the hit side: a target to aim at.
		float r = length(p.xy) / 0.84;
		float d = abs(fract(r * 3.4 - TIME * 0.9) - 0.5);
		float px = fwidth(r) * 3.4;
		float ring = smoothstep(0.28 - px, 0.28 + px, d) * step(0.0, p.z);
		ALBEDO = color.rgb * (0.75 + 0.5 * front) + mix(color.rgb, vec3(1.0), 0.6) * ring * 0.5;
	} else {
		// Fake light as in gear.gdshader, for heavy dark steel.
		vec3 key = normalize((VIEW_MATRIX * vec4(-0.35, 0.8, 0.5, 0.0)).xyz);
		float light = dot(n, key) * 0.5 + 0.5;
		vec3 steel = mix(vec3(0.05, 0.06, 0.09), color.rgb, 0.05);
		vec3 c = steel * (0.18 + light * light * 1.1 + front * 0.25);
		c += vec3(0.55, 0.6, 0.7) * pow(max(dot(n, normalize(key + VIEW)), 0.0), 24.0) * 0.35;
		c += color.rgb * pow(1.0 - front, 3.0) * 0.4;
		// A bright line around every plate, glowing sides.
		float px = fwidth(edge);
		c = mix(c, color.rgb * 1.15, smoothstep(0.78 - px, 0.78 + px, edge));
		ALBEDO = c;
	}
}
