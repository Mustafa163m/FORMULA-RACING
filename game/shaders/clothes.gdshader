shader_type spatial;
// Re-dyes one colour family of an avatar's texture (its shirt) to the team
// colour and leaves skin, hair and the rest as scanned.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 team : source_color = vec3(0.0, 0.2, 0.7);
uniform float hue_from = 0.5;
uniform float hue_to = 0.72;
uniform float min_saturation = 0.12;

vec3 to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

void fragment() {
	vec3 colour = texture(albedo_map, UV).rgb;
	vec3 hsv = to_hsv(pow(colour, vec3(1.0 / 2.2)));
	bool inside = hue_from <= hue_to ? (hsv.x >= hue_from && hsv.x <= hue_to) : (hsv.x >= hue_from || hsv.x <= hue_to);
	if (inside && hsv.y >= min_saturation) {
		float shade = dot(colour, vec3(0.299, 0.587, 0.114));
		colour = team * clamp(shade * 2.2, 0.08, 1.25);
	}
	ALBEDO = colour;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
