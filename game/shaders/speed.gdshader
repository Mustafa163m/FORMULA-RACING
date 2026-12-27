shader_type canvas_item;
// The rush of speed: the corners darken and fine streaks fly outwards.

uniform float amount = 0.0;

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void fragment() {
	vec2 p = UV - vec2(0.5, 0.46);
	float r = length(p * vec2(1.0, 1.25));
	float edge = smoothstep(0.3, 0.72, r);
	float angle = atan(p.y, p.x) * 38.0;
	float ray = floor(angle);
	float thin = 1.0 - abs(fract(angle) - 0.5) * 2.0;
	float run = fract(r * 1.6 - TIME * (1.6 + hash(ray)) + hash(ray + 7.0));
	float streak = step(0.72, hash(ray + 3.0)) * pow(thin, 3.0) * smoothstep(0.0, 0.3, run) * (1.0 - smoothstep(0.3, 0.55, run));
	float light = streak * edge * amount * 0.35;
	float shade = edge * (0.16 + 0.3 * amount);
	float a = shade + light * (1.0 - shade);
	COLOR = vec4(vec3(light / max(a, 0.001)), a);
}
