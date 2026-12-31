shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled;

uniform vec4 tint_color : source_color = vec4(1.0, 0.22, 0.16, 0.12);
uniform float oval_a = 19.0;
uniform float oval_b = 11.0;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float nx = wp.x / oval_a;
	float nz = wp.z / oval_b;
	if (nx * nx + nz * nz > 1.0) {
		discard;
	}
	ALBEDO = tint_color.rgb;
	ALPHA = tint_color.a;
}
