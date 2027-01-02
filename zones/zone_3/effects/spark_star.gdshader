// Comic star for particles, faces the camera. Size and rotation come from the particle.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 core_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 mid_color : source_color = vec3(1.0, 0.88, 0.35);
uniform vec3 edge_color : source_color = vec3(1.0, 0.42, 0.05);
uniform int spikes = 6;

void vertex() {
	VERTEX = MODELVIEW_MATRIX[3].xyz + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.02); // in front of the wire
	COLOR.r = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x) + COLOR.r;
	float spike = abs(fract(angle / TAU * float(spikes)) * 2.0 - 1.0);
	float r = length(p) / mix(0.35, 1.0, spike * spike);
	if (r > 1.0) {
		discard;
	}
	ALBEDO = r < 0.45 ? core_color : (r < 0.75 ? mid_color : edge_color);
}
