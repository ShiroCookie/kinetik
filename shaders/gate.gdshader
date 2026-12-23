// Gate: dark, slightly see-through metal plate with running arrows, hazard
// stripes along the dangerous edge and a green line where it is safe.
shader_type spatial;
render_mode unshaded, depth_draw_opaque;

uniform vec4 safe : source_color = vec4(0.29, 0.87, 0.5, 1.0);
uniform vec4 warn : source_color = vec4(0.98, 0.8, 0.08, 1.0);
// Half the size of the box (BoxMesh UVs are an atlas, so positions are used).
uniform vec3 half_size = vec3(1.6, 0.25, 0.08);
// Points from the plate to its dangerous edge: down for beams, sideways for walls.
uniform vec2 edge_dir = vec2(0.0, -1.0);
uniform vec2 arrow_dir = vec2(0.0, -1.0);
uniform float arrow_size = 0.3;
// Distance between the arrow groups along x.
uniform float spacing = 0.8;

varying vec3 pos;

void vertex() {
	pos = VERTEX;
}

// 0 below the edge, 1 above it, blended over one pixel. MSAA only smooths the
// outlines of meshes, patterns have to do it themselves.
float soft(float edge, float x, float px) {
	return clamp((x - edge) / max(px, 0.00001) + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 fw = fwidth(pos.xy);
	float px = max(fw.x, fw.y);
	float to_edge = dot(half_size.xy, abs(edge_dir)) - dot(pos.xy, edge_dir);
	// Plate with seams.
	vec2 seam = abs(fract(pos.xy / vec2(spacing, 0.5) + 0.5) - 0.5) * vec2(spacing, 0.5);
	float line = (1.0 - smoothstep(0.004, 0.012 + px, min(seam.x, abs(edge_dir.x) > 0.5 ? seam.y : 1.0)))
			* min(1.0, 0.012 / max(px, 0.00001));
	vec3 c = vec3(0.018, 0.024, 0.045) * (0.8 + 0.5 * (pos.y / half_size.y * 0.5 + 0.5)) * (1.0 - line * 0.6);
	float alpha = 0.86;
	// Three arrows per group, lighting up one after the other.
	vec2 centre = vec2(0.0, abs(edge_dir.y) > 0.5 ? 0.07 : 0.0);
	vec2 cell = pos.xy - centre;
	if (abs(edge_dir.y) > 0.5) {
		cell.x = (fract(cell.x / spacing + 0.5) - 0.5) * spacing;
	}
	vec2 a = vec2(dot(cell, arrow_dir), dot(cell, vec2(-arrow_dir.y, arrow_dir.x))) / arrow_size;
	float along = a.x + 0.5 + abs(a.y) * 0.5;
	float apx = px / arrow_size;
	float inside = soft(abs(a.y), 0.42, apx) * soft(0.12, along, apx) * soft(along, 1.12, apx);
	// Stripes from 0.46 to 1.0 of each third.
	float shape = soft(abs(fract(along * 3.0 - 0.23) - 0.5), 0.27, apx * 3.3) * inside;
	float pulse = 0.35 + 0.9 * pow(fract(floor(along * 3.0) / 3.0 - TIME * 1.3) , 2.0);
	c = mix(c, safe.rgb * pulse, shape);
	alpha = max(alpha, shape);
	float stripe = soft(abs(fract((pos.x + pos.y) * 4.5 - 0.25) - 0.5), 0.25, (fw.x + fw.y) * 4.5);
	float hazard = soft(to_edge, 0.12, px);
	c = mix(c, mix(vec3(0.006, 0.006, 0.012), warn.rgb * 0.95, stripe), hazard);
	alpha = max(alpha, hazard);
	c = mix(c, safe.rgb * 1.3, soft(to_edge, 0.022, px));
	ALBEDO = c;
	ALPHA = alpha;
}
