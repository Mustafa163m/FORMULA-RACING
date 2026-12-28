shader_type spatial;
// No anisotropic filter here or anywhere: on the iPhone (Metal) it needs a
// sampler slot that does not exist and the surface is then not drawn at all.
// Racing asphalt: scanned 4K surface, rubber laid on the racing line, broad
// colour variation so the tiling never shows, and standing water when wet.
render_mode cull_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_map : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.6, 0.61, 0.64);
uniform float uv_metres = 9.0;
uniform float half_width = 7.0;
uniform float wetness = 0.0;

varying float line_at;
varying float braking;
varying vec2 metres;

void vertex() {
	line_at = (COLOR.r * 2.0 - 1.0) * half_width;
	braking = COLOR.g;
	metres = UV * uv_metres;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// two differently turned samples, traded by a slow noise, hide the repeat
	vec2 turned = UV.yx * 0.83 + vec2(0.37, 0.61);
	float swap = smoothstep(0.35, 0.65, noise(metres * vec2(0.19, 0.11) + 17.0));
	vec3 base = mix(texture(albedo_map, UV, -0.6).rgb, texture(albedo_map, turned, -0.6).rgb, swap) * tint;
	float broad = noise(metres * 0.07) * 0.6 + noise(metres * 0.31) * 0.4;
	base *= 0.84 + broad * 0.32;
	// two tyre tracks of rubber either side of the racing line
	float d = abs(metres.x - line_at);
	float rubber = max(1.0 - smoothstep(0.2, 0.75, abs(d - 0.8)), (1.0 - smoothstep(0.5, 2.8, d)) * 0.55);
	rubber *= 0.75 + 0.25 * noise(vec2(metres.x * 6.0, metres.y * 0.25));
	base *= 1.0 - rubber * 0.34;
	float rough = texture(rough_map, UV).r * 0.95 - rubber * 0.12;
	// black skid marks where everybody stamps on the brakes
	if (braking > 0.0) {
		float wheel = 1.0 - smoothstep(0.09, 0.2, abs(d - 0.8));
		float broken = smoothstep(0.25, 0.7, noise(vec2(metres.x * 2.5, metres.y * 0.09)));
		base *= 1.0 - wheel * broken * braking * 0.6;
	}
	// cut-and-filled repairs, as on any street that has been dug up
	vec2 slab = vec2(metres.x / 3.2 + 0.5, metres.y / 7.0);
	vec2 patch_cell = floor(slab);
	if (hash(patch_cell + 41.0) > 0.93) {
		vec2 e = min(fract(slab), 1.0 - fract(slab)) * vec2(3.2, 7.0);
		float inside = step(0.35, min(e.x, e.y));
		float seam = inside * (1.0 - step(0.41, min(e.x, e.y)));
		base *= mix(1.0, mix(0.72, 1.18, step(0.5, hash(patch_cell))), inside);
		base *= 1.0 - seam * 0.5;
	}
	vec3 bumps = texture(normal_map, UV).rgb;
	float depth = 1.0;
	if (wetness > 0.0) {
		float puddle = smoothstep(0.52, 0.72, noise(metres * vec2(0.22, 0.09)) * 0.7 + noise(metres * 0.8) * 0.3) * wetness;
		base *= mix(1.0, 0.5, wetness);
		rough = mix(rough, mix(0.28, 0.03, puddle), wetness);
		depth = 1.0 - max(puddle, wetness * 0.4);
	}
	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = 0.5;
	NORMAL_MAP = bumps;
	NORMAL_MAP_DEPTH = depth;
}
