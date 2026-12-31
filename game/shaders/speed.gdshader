shader_type canvas_item;
// The rush of speed: the edges of the picture blur outwards, the corners darken
// and fine streaks fly past. The player's own car stays sharp.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 0.0;
uniform float blur = 0.0;

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void fragment() {
	vec2 p = UV - vec2(0.5, 0.46);
	float r = length(p * vec2(1.0, 1.25));
	float edge = smoothstep(0.3, 0.72, r);
	// the car sits low in the middle of the chase view
	float car = smoothstep(0.75, 1.25, length((UV - vec2(0.5, 0.7)) * vec2(2.3, 3.0)));
	float smear = blur * edge * car * 0.045;
	vec3 seen = textureLod(screen, SCREEN_UV, 0.0).rgb;
	if (smear > 0.0004) {
		vec2 step_uv = (SCREEN_UV - vec2(0.5, 0.46)) * smear / 5.0;
		for (int i = 1; i < 6; i++) {
			seen += textureLod(screen, SCREEN_UV - step_uv * float(i), 0.0).rgb;
		}
		seen /= 6.0;
	}
	float angle = atan(p.y, p.x) * 38.0;
	float ray = floor(angle);
	float thin = 1.0 - abs(fract(angle) - 0.5) * 2.0;
	float run = fract(r * 1.6 - TIME * (1.6 + hash(ray)) + hash(ray + 7.0));
	float streak = step(0.72, hash(ray + 3.0)) * pow(thin, 3.0) * smoothstep(0.0, 0.3, run) * (1.0 - smoothstep(0.3, 0.55, run));
	float light = streak * edge * amount * 0.35;
	float shade = edge * (0.16 + 0.3 * amount);
	COLOR = vec4(seen * (1.0 - shade) + vec3(light), 1.0);
}
