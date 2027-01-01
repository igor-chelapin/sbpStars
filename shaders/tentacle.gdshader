shader_type spatial;
render_mode cull_disabled;

void fragment() {
	float vein = pow(0.5 + 0.5 * sin(UV.x * 40.0 - TIME * 7.0 + sin(UV.y * 12.6) * 2.0), 6.0);
	ALBEDO = mix(vec3(0.11, 0.0, 0.015), vec3(0.35, 0.02, 0.03), UV.x);
	ROUGHNESS = 0.25;
	SPECULAR = 0.7;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	EMISSION = vec3(1.0, 0.03, 0.06) * (vein * (0.35 + UV.x * 1.6) + rim * 0.45);
}
