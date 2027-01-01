shader_type spatial;
// Мокрый асфальт с лужами и кругами от дождя.

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nr_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float scale = 2.6;
uniform vec3 tint : source_color = vec3(0.6, 0.6, 0.66);
uniform float rain = 1.0;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 ripple(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float ph = fract(TIME * 1.3 + hash(cell));
	vec2 c = (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.5;
	vec2 d = f - c;
	float r = length(d);
	float ring = sin((r - ph * 0.45) * 60.0) * smoothstep(0.06, 0.0, abs(r - ph * 0.45)) * (1.0 - ph);
	return normalize(d + 0.0001) * ring;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz / scale;
	float n = texture(noise_tex, wpos.xz / 19.0).r;
	float puddle = smoothstep(0.54, 0.6, n);
	float damp = smoothstep(0.4, 0.58, n);
	vec3 a = texture(albedo_tex, uv).rgb * tint;
	a *= mix(1.0, 0.65, damp);
	ALBEDO = mix(a, a * 0.35, puddle);
	vec3 nr = texture(nr_tex, uv).rgb;
	vec2 nm = mix(nr.rg, vec2(0.5), puddle);
	nm += ripple(wpos.xz * 2.4) * 0.22 * puddle * rain;
	NORMAL_MAP = vec3(nm, 1.0);
	ROUGHNESS = mix(mix(0.75, 0.42, damp), 0.04, puddle);
	SPECULAR = mix(0.35, 0.9, puddle);
	METALLIC = puddle * 0.25;
}
