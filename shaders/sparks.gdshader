// All sparks of the finale in one draw call. The graphics chip moves them, the
// game only says when and where: slots[0..4] = hits, slots[5] = the burst.
// INSTANCE_CUSTOM: speed in m/s and the slot plus a random fraction.
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 slots[6]; // xyz: place, w: seconds since then, below 0 = not used

varying float fade;

void vertex() {
	int slot = int(INSTANCE_CUSTOM.w);
	float rnd = fract(INSTANCE_CUSTOM.w);
	float age = slots[slot].w;
	bool big = slot == 5;
	float life = big ? 0.8 + rnd * 0.8 : 0.22 + rnd * 0.16;
	vec3 v = INSTANCE_CUSTOM.xyz;
	if (!big) {
		// Along the surface, not into the face of the player.
		vec3 out_dir = normalize(slots[slot].xyz);
		v += out_dir * (abs(dot(v, out_dir)) * 0.4 - dot(v, out_dir));
	}
	float drag = big ? 2.2 : 3.0;
	float slow = exp(-drag * max(age, 0.0));
	vec3 pos = slots[slot].xyz + v * (1.0 - slow) / drag;
	pos.y -= (big ? 1.3 : 0.8) * age * age;
	vec3 now = v * slow - vec3(0.0, 2.6 * age, 0.0);
	fade = age < 0.0 || age > life ? 0.0 : 1.0 - age / life;
	// A thin streak along the flight, turned to the camera.
	vec3 along = (VIEW_MATRIX * MODEL_MATRIX * vec4(now, 0.0)).xyz;
	vec3 at = (VIEW_MATRIX * MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 across = normalize(cross(along, at) + vec3(0.00001));
	float wide = (big ? 0.034 : 0.009) * (0.5 + rnd) * step(0.001, fade);
	float tail = clamp(length(now) * 0.05, wide, 0.3) * step(0.001, fade);
	VERTEX = at + normalize(along + vec3(0.00001)) * VERTEX.y * tail + across * VERTEX.x * wide;
}

void fragment() {
	float g = max(0.0, 1.0 - length(UV - 0.5) * 2.0);
	ALBEDO = COLOR.rgb * g * fade * 2.5;
}
