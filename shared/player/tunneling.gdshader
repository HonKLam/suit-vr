// XR Tools vignette without fog and equally narrow on every headset.
// radius and fade are tangents of the view angle.
shader_type spatial;
render_mode depth_test_disabled, skip_vertex_transform, unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform float radius = 1.0;
uniform float fade = 0.15;

varying float dist;

void vertex() {
	bool is_inner = length(VERTEX.xy) < 1.5;
	dist = is_inner ? radius : 4.0;
	vec4 ahead = PROJECTION_MATRIX * vec4(0.0, 0.0, 100.0, 1.0); // where this eye looks straight ahead
	vec2 scale = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	float z = PROJECTION_MATRIX[2][2] < 0.0 ? 0.0 : 1.0;
	POSITION = vec4(normalize(VERTEX.xy) * dist * scale + ahead.xy / ahead.w, z, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = clamp((dist - radius) / fade, 0.0, 1.0);
}
