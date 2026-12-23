// Floating low-poly rocks: flat dark faces with a coloured edge light.
shader_type spatial;
render_mode unshaded;

uniform vec4 line_color : source_color;
uniform float pulse = 0.0;

varying vec3 pos;

void vertex() {
	float t = TIME * (0.08 + 0.05 * fract(float(INSTANCE_ID) * 0.37)) + float(INSTANCE_ID);
	float s = sin(t);
	float c = cos(t);
	VERTEX.xz = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xz;
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(pos), dFdy(pos)));
	vec3 v = normalize(CAMERA_POSITION_WORLD - pos);
	n *= sign(dot(n, v));
	float sun = max(dot(n, normalize(vec3(0.0, 0.35, -1.0))), 0.0);
	float rim = pow(1.0 - max(dot(n, v), 0.0), 2.0);
	ALBEDO = line_color.rgb * (0.05 + sun * 0.45 + rim * (0.35 + pulse * 0.4));
}
