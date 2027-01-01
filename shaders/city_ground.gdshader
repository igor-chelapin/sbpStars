shader_type spatial;
// Земля по карте: красный канал маски — асфальт, зелёный — дорожки, синий — газон.

uniform sampler2D mask : filter_linear;
uniform float half_size = 200.0;
uniform sampler2D asphalt_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D path_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D path_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.9, 0.9, 0.96);
uniform float path_scale = 2.4;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 ripple(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float ph = fract(TIME * 1.3 + hash(cell));
	vec2 d = f - (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.5;
	float r = length(d);
	float ring = sin((r - ph * 0.45) * 60.0) * smoothstep(0.06, 0.0, abs(r - ph * 0.45)) * (1.0 - ph);
	return normalize(d + 0.0001) * ring;
}

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wpos.xz;
	float n = texture(noise_tex, p / 23.0).r;
	float n2 = texture(noise_tex, p / 5.0).r;
	vec3 k = texture(mask, p / (half_size * 2.0) + 0.5).rgb;
	float edge = (n2 - 0.5) * 0.5;
	float road = smoothstep(0.35, 0.65, k.r + edge * 0.6);
	float path = smoothstep(0.35, 0.65, k.g + edge * 0.6) * (1.0 - road);
	float grass = (1.0 - road) * (1.0 - path) * smoothstep(0.3, 0.7, k.b + edge);
	float dirt = max(0.0, 1.0 - road - path - grass);
	vec3 a = texture(asphalt_c, p / 3.6).rgb * 1.9 * road;
	a += texture(path_c, p / path_scale).rgb * vec3(0.72, 0.68, 0.6) * path;
	vec3 g = texture(grass_c, p / 2.7).rgb;
	a += g * vec3(1.0, 0.95, 0.75) * grass;
	a += mix(g, vec3(0.2, 0.15, 0.1), 0.72) * 0.75 * dirt;
	vec3 nr = texture(asphalt_n, p / 3.6).rgb * road + texture(path_n, p / path_scale).rgb * path + texture(grass_n, p / 2.7).rgb * (grass + dirt);
	float hard = road + path + dirt * 0.8;
	float puddle = smoothstep(0.55, 0.61, n) * smoothstep(0.35, 0.75, hard);
	float damp = smoothstep(0.42, 0.58, n);
	a *= tint * mix(1.0, 0.68, damp);
	ALBEDO = mix(a, a * 0.3, puddle);
	vec2 nm = mix(nr.rg, vec2(0.5), puddle) + ripple(p * 2.4) * 0.2 * puddle;
	NORMAL_MAP = vec3(nm, 1.0);
	ROUGHNESS = mix(mix(0.82, 0.45, damp * hard), 0.05, puddle);
	SPECULAR = mix(0.35, 0.9, puddle);
	METALLIC = puddle * 0.25;
}
