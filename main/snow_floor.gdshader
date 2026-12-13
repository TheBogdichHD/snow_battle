shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Procedural snow surface: wind ripples, soft undulation, view-dependent glints.

uniform vec3 snow_color : source_color = vec3(0.97, 0.98, 1.0);
uniform vec3 snow_shade_color : source_color = vec3(0.78, 0.85, 0.95);
uniform float bump_strength = 0.07;
uniform float ripple_scale = 0.45;

varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	return value_noise(p) * 0.65 + value_noise(p * 2.13 + 17.7) * 0.35;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = world_pos.xz;
	// Slow wind drift gives the ripples a frozen, living surface.
	vec2 ripple_uv = vec2(wp.x * ripple_scale * 0.7, wp.y * ripple_scale * 1.8) + vec2(TIME * 0.01, 0.0);
	float ripple = fbm2(ripple_uv);
	float grain = value_noise(wp * 9.0);

	// Bump from the ripple height field (finite differences, 3 taps).
	float e = 0.35;
	float h0 = fbm2(ripple_uv);
	float hx = fbm2(ripple_uv + vec2(e, 0.0));
	float hz = fbm2(ripple_uv + vec2(0.0, e));
	vec3 world_normal = normalize(vec3((h0 - hx) * bump_strength * 8.0, 1.0, (h0 - hz) * bump_strength * 8.0));
	world_normal = normalize(MODEL_NORMAL_MATRIX * world_normal);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	// Snow body color: shaded hollows, bright crests, faint cool tint.
	vec3 albedo = mix(snow_shade_color, snow_color, smoothstep(0.3, 0.75, ripple));
	albedo *= (0.96 + 0.08 * grain);
	ALBEDO = albedo;

	// Snow is rough but still glossy in the sun.
	ROUGHNESS = 0.72;
	SPECULAR = 0.4;
}
