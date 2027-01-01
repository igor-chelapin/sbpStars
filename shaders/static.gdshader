shader_type spatial;
render_mode unshaded;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	float n = hash(floor(UV * vec2(140.0, 100.0)) + fract(TIME * 17.0) * 91.0);
	float bar = smoothstep(0.1, 0.0, abs(fract(UV.y - TIME * 0.35) - 0.5));
	ALBEDO = vec3(n * 0.55 + bar * 0.25) * vec3(0.75, 0.85, 1.0);
}
