shader_type spatial;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	vec2 a = texture(noise_tex, p * 0.05 + TIME * vec2(0.012, 0.004)).rg;
	float b = texture(noise_tex, p * 0.13 - TIME * vec2(0.01, 0.016)).r;
	ALBEDO = vec3(0.004, 0.009, 0.014);
	NORMAL_MAP = vec3(0.5 + (a.x - 0.5) * 0.5, 0.5 + (b - 0.5) * 0.5, 1.0);
	ROUGHNESS = 0.07;
	METALLIC = 0.5;
	SPECULAR = 0.9;
}
