shader_type sky;

uniform vec3 horizon : source_color = vec3(0.07, 0.065, 0.1);
uniform vec3 zenith : source_color = vec3(0.008, 0.012, 0.03);
uniform vec3 moon_dir = vec3(0.25, 0.45, -0.85);
uniform sampler2D noise_tex : repeat_enable;

void sky() {
	vec3 d = EYEDIR;
	float h = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(h, 0.45));
	vec2 uv = d.xz / (abs(d.y) + 0.35);
	float c = texture(noise_tex, uv * 0.18 + vec2(TIME * 0.006, 0.0)).r * 0.65
		+ texture(noise_tex, uv * 0.47 - vec2(TIME * 0.01, 0.003)).r * 0.35;
	float cloud = smoothstep(0.45, 0.75, c) * smoothstep(0.0, 0.15, d.y);
	vec3 md = normalize(moon_dir);
	float m = dot(d, md);
	float disk = smoothstep(0.99935, 0.99955, m);
	float halo = pow(max(m, 0.0), 60.0) * 0.35 + pow(max(m, 0.0), 600.0) * 0.6;
	col = mix(col, vec3(0.05, 0.055, 0.085) + halo * vec3(0.5, 0.55, 0.7), cloud * 0.85);
	col += halo * vec3(0.18, 0.2, 0.3) * (1.0 - cloud * 0.5);
	col += disk * vec3(2.2, 2.1, 1.9) * (1.0 - cloud * 0.8);
	COLOR = col;
}
