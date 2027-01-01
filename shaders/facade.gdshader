shader_type spatial;
// Фасад: стена из текстуры, а окна рисуются прямо в шейдере по этажам и пролётам.
// UV = (пролёты, метры вверх), UV2 = (метры вдоль, зерно дома), COLOR = (этажи/20, ширина пролёта/10, есть ли окна, высота этажа/5)

uniform sampler2D wall_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tex_scale = 2.2;
uniform float seams = 0.0;
uniform float plinth = 0.9;
uniform vec2 win = vec2(1.35, 1.45);
uniform float lit_p = 0.1;
uniform float power = 1.0;
uniform float glass_wall = 0.0;
uniform vec3 frame_col : source_color = vec3(0.62, 0.62, 0.58);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 m = vec2(UV2.x, UV.y);
	float seed = UV2.y;
	float bw = COLOR.g * 10.0;
	float floors = floor(COLOR.r * 20.0 + 0.5);
	float fh = COLOR.a * 5.0;
	vec2 t = vec2(m.x, -m.y) / tex_scale;
	vec3 wall = texture(wall_c, t).rgb * tint;
	vec3 nr = texture(wall_n, t).rgb;
	float grime = texture(noise_tex, vec2(m.x * 0.07 + seed, m.y * 0.015)).r;
	float blot = texture(noise_tex, m * 0.045 + seed).r;
	wall *= mix(0.55, 1.05, smoothstep(0.32, 0.62, grime)) * mix(0.75, 1.1, blot);
	wall *= 0.6 + 0.4 * smoothstep(0.0, 1.6, m.y);
	if (m.y < plinth) wall *= 0.55;
	float rough = clamp(nr.b + 0.05, 0.0, 1.0);
	float metal = 0.0;
	vec2 nm = nr.rg;
	vec3 em = vec3(0.0);
	float fy = m.y - plinth;
	vec2 cell = vec2(floor(UV.x), floor(fy / fh));
	if (seams > 0.5) {
		float sx = abs(fract(UV.x + 0.5) - 0.5) * bw;
		float sy = abs(fract(fy / fh + 0.5) - 0.5) * fh;
		float s = min(sx, sy);
		wall *= mix(0.35, 1.0, smoothstep(0.015, 0.05, s));
	}
	if (COLOR.b > 0.5 && cell.y >= 0.0 && cell.y < floors) {
		float h = hash(cell + seed * 17.0);
		vec2 w = win;
		if (glass_wall > 0.5) w = vec2(bw - 0.12, fh - 0.5);
		vec2 q = vec2((fract(UV.x) - 0.5) * bw, fy - cell.y * fh - fh * 0.5);
		vec2 d = abs(q) - w * 0.5;
		float sd = max(d.x, d.y);
		if (sd < 0.0) {
			float fr = step(-0.06, sd);
			if (glass_wall < 0.5) {
				fr = max(fr, step(abs(q.x + 0.12), 0.03));
				fr = max(fr, step(abs(q.y - w.y * 0.2), 0.025) * step(-0.12, q.x));
			}
			// стекло утоплено: тень сверху и слева
			float sh = smoothstep(0.0, 0.22, min(w.y * 0.5 - q.y, q.x + w.x * 0.5));
			if (fr > 0.5) {
				wall = frame_col * (0.55 + 0.45 * blot) * mix(0.5, 1.0, sh);
				rough = 0.6;
			} else {
				vec2 par = vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL)) / max(dot(VIEW, NORMAL), 0.25) * 0.45;
				vec2 in_q = q - par;
				float lit = step(1.0 - lit_p, h) * step(hash(cell.yx + seed), power);
				vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(1.0, 0.82, 0.55), hash(cell * 3.1 + seed));
				float tv = step(0.985 - lit_p * 0.02, hash(cell * 7.7 + seed)) * step(0.5, power);
				float curtain = smoothstep(0.1, 0.34, abs(q.x) / w.x) * (0.8 + 0.2 * sin(q.x * 31.0));
				float lamp = exp(-dot(in_q - vec2(0.0, 0.55), in_q - vec2(0.0, 0.55)) * 1.6);
				vec3 room = warm * (0.28 + 0.95 * lamp);
				room *= mix(1.0, 0.45, curtain);
				// иногда в окне кто-то стоит
				float who = step(0.82, hash(cell * 5.3 + seed));
				vec2 b = in_q - vec2(0.15, -0.32);
				float body = min(length((b - vec2(0.0, 0.42)) * vec2(1.0, 0.85)) - 0.13, max(abs(b.x) - 0.24 + max(b.y - 0.12, 0.0) * 0.9, b.y - 0.28));
				room *= mix(1.0, smoothstep(-0.02, 0.05, body), who);
				em = room * lit * 1.5;
				em += vec3(0.25, 0.4, 0.9) * tv * (1.0 - lit) * (0.25 + 0.2 * sin(TIME * 9.0 + seed) * sin(TIME * 23.0 + h * 9.0));
				wall = vec3(0.012, 0.016, 0.024);
				rough = 0.06;
				metal = 0.55;
				nm = vec2(0.5) + (vec2(hash(cell), hash(cell + 3.0)) - 0.5) * 0.05;
			}
		} else {
			if (q.y < -w.y * 0.5 && q.y > -w.y * 0.5 - 0.09 && abs(q.x) < w.x * 0.5 + 0.09) wall = vec3(0.3) * (0.6 + 0.4 * blot);
			// потёки под подоконником
			if (q.y < -w.y * 0.5 - 0.09 && abs(q.x) < w.x * 0.5) wall *= mix(0.72, 1.0, smoothstep(0.0, 0.9, -q.y - w.y * 0.5));
			wall *= mix(0.6, 1.0, smoothstep(0.0, 0.05, sd));
		}
	}
	ALBEDO = wall;
	NORMAL_MAP = vec3(nm, 1.0);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.4;
	EMISSION = em;
}
