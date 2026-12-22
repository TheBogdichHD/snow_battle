shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform vec4 aura_color : source_color = vec4(1.0, 0.46, 0.2, 1.0);
uniform float pulse_speed = 4.5;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float outer_ring = smoothstep(0.7, 0.8, d) * (1.0 - smoothstep(0.86, 0.95, d));
	float soft_fill = (1.0 - smoothstep(0.0, 0.92, d)) * 0.2;
	float pulse = 0.72 + 0.28 * sin(TIME * pulse_speed - d * 5.0);
	float angle = atan(p.y, p.x);
	float rays = pow(max(0.0, cos(angle * 8.0 + TIME * 1.4)), 10.0);
	float ray_band = smoothstep(0.28, 0.7, d) * (1.0 - smoothstep(0.74, 0.86, d));
	float core = (1.0 - smoothstep(0.0, 0.2, d)) * 0.35;
	float alpha = outer_ring * pulse + soft_fill * pulse + rays * ray_band * 0.55 + core;
	ALBEDO = aura_color.rgb * (0.95 + outer_ring * 0.35);
	ALPHA = clamp(alpha * aura_color.a, 0.0, 1.0) * step(d, 0.99);
}
