// SHIELD-01-HF2：順劈斬 270° 地面預警。只用 sprite 序列幀貼圖，以角度遮罩把背後 90° 裁掉。
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
uniform int hframes = 10;
uniform int frame = 0;
uniform vec2 face_xz = vec2(1.0, 0.0);
uniform float half_angle = 2.3561945; // 135°
uniform float alpha_mul = 1.0;

varying vec3 v_world;
varying vec3 v_center;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	// Sprite3D 已依自身 frame 切好單格 UV，這裡直接取樣
	vec2 uv = UV;
	vec4 c = texture(tex, uv);
	vec2 d = v_world.xz - v_center.xz;
	if (length(d) > 0.0005) {
		float cs = dot(normalize(d), normalize(face_xz));
		if (cs < cos(half_angle)) {
			c.a = 0.0;
		}
	}
	ALBEDO = c.rgb * COLOR.rgb;
	ALPHA = c.a * COLOR.a * alpha_mul;
}
