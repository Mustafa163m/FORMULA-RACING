shader_type spatial;
// The Tigris: silted green-brown water with a slow current.
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float t = TIME;
	vec2 slope = vec2(
		sin(p.x * 0.21 + t * 0.9) * 0.5 + sin((p.x + p.y) * 0.57 + t * 1.6) * 0.3 + sin(p.y * 1.31 - t * 2.1) * 0.2,
		cos(p.y * 0.17 + t * 0.7) * 0.5 + cos((p.y - p.x) * 0.49 - t * 1.4) * 0.3 + cos(p.x * 1.17 + t * 1.9) * 0.2);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x * 0.09, 1.0, slope.y * 0.09)), 0.0)).xyz);
	ALBEDO = vec3(0.09, 0.105, 0.07);
	ROUGHNESS = 0.07;
	METALLIC = 0.15;
	SPECULAR = 0.6;
}
