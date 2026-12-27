shader_type spatial;
// Lacquered helmet shell with one of four original liveries, painted from the
// position on the shell so it needs no texture.

uniform vec3 base : source_color = vec3(0.02, 0.09, 0.42);
uniform vec3 second : source_color = vec3(0.85, 0.87, 0.9);
uniform vec3 accent : source_color = vec3(0.0, 0.8, 1.0);
uniform int style = 0;

varying vec3 at;

void vertex() {
	at = VERTEX / vec3(0.116, 0.126, 0.134);
}

// 1 where v is above zero, with a smooth edge one pixel wide
float above(float v) {
	float w = fwidth(v) + 1e-4;
	return smoothstep(-w, w, v);
}

float stripe(float v, float half_width) {
	return above(half_width - abs(v));
}

void fragment() {
	float x = abs(at.x);
	float y = at.y;
	float z = at.z;
	vec3 c = base;
	if (style == 0) {
		c = mix(c, second, above(y - 0.62 - 0.22 * z));
		float swoosh = y - 0.05 + 0.34 * z - 0.22 * z * z;
		c = mix(c, accent, stripe(swoosh + 0.3, 0.09));
		c = mix(c, second, stripe(swoosh + 0.46, 0.035));
		c = mix(c, accent, stripe(x, 0.13) * above(y - 0.5));
	} else if (style == 1) {
		float wave = y - 0.16 * sin(z * 4.2) - 0.08;
		c = mix(c, second, above(-wave - 0.22));
		c = mix(c, accent, stripe(wave + 0.12, 0.1));
		c = mix(c, second, stripe(x - 0.3, 0.06) * above(y - 0.45));
	} else if (style == 2) {
		float ray = sin(atan(x, z) * 9.0);
		c = mix(c, accent, above(ray) * above(y - 0.56));
		c = mix(c, second, stripe(y - 0.52, 0.055));
		c = mix(c, second, above(-y - 0.42 + 0.2 * z));
		c = mix(c, accent, stripe(y + 0.34 - 0.2 * z, 0.05));
	} else {
		float chevron = fract((y + x * 0.75 - z * 0.35) * 2.2);
		float low = above(0.2 - y);
		c = mix(c, accent, above(chevron - 0.6) * low);
		c = mix(c, second, above(chevron - 0.86) * low);
		c = mix(c, second, stripe(x, 0.2) * above(y - 0.2));
		c = mix(c, accent, stripe(x - 0.29, 0.05) * above(y - 0.2));
	}
	// dark padding around the neck opening
	c = mix(c, vec3(0.008), above(-y - 0.66));
	ALBEDO = c;
	ROUGHNESS = 0.2;
	METALLIC = 0.2;
	SPECULAR = 0.6;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.03;
}
