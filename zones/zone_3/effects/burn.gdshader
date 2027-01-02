// Lies over the wire: glows behind the fuse sparks from yellow to red, then charred.
// UV.x = meters along the wire.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform float head = 0.0;
uniform float touched = 0.0;
uniform float cooled = 0.0; // 0..1, the glow catches up with the head
uniform float glow_length = 0.9;
uniform vec3 hot_color : source_color = vec3(1.0, 0.95, 0.6);
uniform vec3 mid_color : source_color = vec3(1.0, 0.5, 0.05);
uniform vec3 deep_color : source_color = vec3(0.75, 0.1, 0.03);
uniform vec3 char_color : source_color = vec3(0.07, 0.05, 0.05);

void vertex() {
	VERTEX += NORMAL * 0.0005; // no flickering with the wire below
}

void fragment() {
	if (UV.x < head || UV.x > touched) {
		discard;
	}
	float age = (UV.x - head) / glow_length + cooled;
	vec3 color = mix(hot_color, mid_color, smoothstep(0.0, 0.4, age));
	color = mix(color, deep_color, smoothstep(0.3, 0.75, age));
	ALBEDO = mix(color, char_color, smoothstep(0.6, 1.0, age));
}
