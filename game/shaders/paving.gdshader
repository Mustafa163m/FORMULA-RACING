shader_type spatial;
render_mode cull_disabled;
// Baghdad pavement of "muqarnas" paving blocks: 24 x 12 cm in running bond,
// sandy grey with bands of red and yellow, bevelled, stained and repaired.

varying vec3 at;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 size = vec2(0.24, 0.12);
	float course = floor(at.z / size.y);
	vec2 q = vec2(at.x / size.x + mod(course, 2.0) * 0.5, at.z / size.y);
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float footprint = max(fwidth(at.x), fwidth(at.z));
	// detail fades out before it can shimmer
	float near = 1.0 - smoothstep(0.012, 0.05, footprint);
	// metres from the nearest joint
	vec2 edge = min(f, 1.0 - f) * size;
	float joint = (1.0 - smoothstep(0.004, 0.008, min(edge.x, edge.y))) * near;

	// a band of colour every few courses, as the city lays them
	float band = mod(floor(course / 4.0), 4.0);
	vec3 grey = vec3(0.30, 0.27, 0.23);
	vec3 paint = band < 0.5 ? vec3(0.27, 0.10, 0.07) : (band > 1.5 && band < 2.5 ? vec3(0.38, 0.27, 0.10) : grey);
	vec3 stone = mix(mix(grey, paint, 0.3), paint, near);
	stone *= mix(1.0, 0.8 + hash(cell) * 0.4, near);
	// a few blocks were replaced by new ones, a few are cracked
	float odd = hash(cell + 19.0);
	if (odd > 0.965) stone = mix(stone, grey * 1.35, near);
	float crack = step(0.975, hash(cell + 7.0)) * (1.0 - smoothstep(0.02, 0.05, abs(f.x - 0.5 + (f.y - 0.5) * 0.6 + noise(at.xz * 40.0) * 0.12 - 0.06))) * near;
	// grit inside the concrete, dust and old stains over everything
	stone *= 1.0 + (noise(at.xz * 90.0) - 0.5) * 0.35 * near;
	float dust = smoothstep(0.45, 0.8, noise(at.xz * 0.55) * 0.65 + noise(at.xz * 2.3) * 0.35);
	stone = mix(stone, vec3(0.36, 0.29, 0.19), dust * 0.55);
	stone *= 1.0 - smoothstep(0.68, 0.82, noise(at.xz * 1.1 + 31.0)) * 0.28;
	vec3 sand = vec3(0.12, 0.095, 0.065);
	ALBEDO = mix(stone, sand, max(joint, crack * 0.8));
	ROUGHNESS = 0.93;
	SPECULAR = 0.3;
	// bevelled edges catch the sun
	vec2 slope = (1.0 - smoothstep(0.004, 0.018, edge)) * sign(f - 0.5) * 0.55 * near;
	NORMAL = normalize((VIEW_MATRIX * vec4(slope.x, 1.0, slope.y, 0.0)).xyz);
}
