shader_type canvas_item;
// Постобработка: зерно, виньетка, хроматическая аберрация, кровь, голод, помехи.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain = 0.055;
uniform float vignette = 1.0;
uniform float aberration = 0.0012;
uniform float blood = 0.0;
uniform float hunger = 0.0;
uniform float glitch = 0.0;
uniform float fade = 0.0;
uniform float flash = 0.0;
uniform float wobble = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	uv += vec2(sin(uv.y * 9.0 + TIME * 2.3), cos(uv.x * 7.0 + TIME * 1.7)) * 0.006 * wobble;
	if (glitch > 0.01) {
		float band = floor(uv.y * 24.0);
		float k = hash(vec2(band, floor(TIME * 28.0)));
		if (k > 0.6) uv.x += (k - 0.8) * 0.25 * glitch;
	}
	vec2 off = c * (aberration + glitch * 0.02 + hunger * 0.006 + blood * 0.006) * dot(c, c) * 6.0;
	vec3 col;
	col.r = texture(screen, uv + off).r;
	col.g = texture(screen, uv).g;
	col.b = texture(screen, uv - off).b;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l) * vec3(1.15, 0.72, 0.72), hunger * 0.65);
	float edge = smoothstep(0.18, 0.75, length(c * vec2(1.0, 0.9)));
	col *= 1.0 - edge * 0.75 * vignette;
	float veins = hash(floor(uv * vec2(90.0, 50.0))) * 0.25 + 0.75;
	col = mix(col, vec3(0.35, 0.0, 0.0) * veins, clamp(edge * blood * 1.6 + blood * 0.18, 0.0, 0.92));
	col += (hash(uv * 800.0 + fract(TIME * 13.0)) - 0.5) * grain * (1.0 + glitch * 3.0);
	col = mix(col, vec3(1.0, 0.85, 0.85), flash);
	col *= 1.0 - fade;
	COLOR = vec4(col, 1.0);
}
