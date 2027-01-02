// Bright core with a soft blue glow. UV.y = across, UV2.x = width (m), NORMAL = direction of the arc.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, skip_vertex_transform;

uniform vec3 core_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 mid_color : source_color = vec3(0.35, 0.9, 1.0);
uniform vec3 glow_color : source_color = vec3(0.05, 0.3, 1.0);
uniform float core_width : hint_range(0.01, 0.5) = 0.13;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	VERTEX = center + normalize(cross(along, center)) * (UV.y - 0.5) * UV2.x;
}

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float core = 1.0 - smoothstep(core_width * 0.6, core_width * 1.4, across);
	float glow = pow(1.0 - across, 1.8);
	ALBEDO = mix(mix(glow_color, mid_color, smoothstep(0.15, 0.7, glow)), core_color, core);
	ALPHA = max(core, glow * 0.95);
}
