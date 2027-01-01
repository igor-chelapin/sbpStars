shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D noise_tex : repeat_enable;
uniform vec3 color : source_color = vec3(0.18, 0.19, 0.27);
uniform float density = 0.3;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = texture(noise_tex, wpos.xz * 0.06 + vec2(TIME * 0.018, TIME * 0.007)).r;
	float b = texture(noise_tex, wpos.xz * 0.13 - vec2(TIME * 0.012, 0.0)).r;
	vec2 e = abs(UV - 0.5) * 2.0;
	float soft = (1.0 - smoothstep(0.6, 1.0, max(e.x, e.y)));
	float near = smoothstep(1.0, 6.0, -VERTEX.z);
	ALBEDO = color;
	ALPHA = smoothstep(0.3, 0.8, a * 0.6 + b * 0.4) * density * soft * near;
}
