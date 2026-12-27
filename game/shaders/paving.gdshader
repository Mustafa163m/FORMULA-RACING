shader_type spatial;
render_mode cull_disabled;
// Baghdad pavement: small square concrete pavers, grey with red courses.

varying vec3 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = at.xz / 0.4;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	// joints fade out before they can shimmer
	float near = 1.0 - smoothstep(0.02, 0.09, max(fwidth(at.x), fwidth(at.z)));
	float joint = max(step(f.x, 0.06), step(f.y, 0.06)) * near;
	float red = step(mod(cell.x + cell.y, 6.0), 0.5);
	vec3 stone = mix(vec3(0.27, 0.25, 0.22), vec3(0.25, 0.09, 0.06), red * near);
	stone *= 0.86 + hash(cell) * 0.28 * near;
	stone *= 0.85 + 0.3 * hash(floor(at.xz / 3.7));
	ALBEDO = mix(stone, stone * 0.55, joint);
	ROUGHNESS = 0.9;
}
