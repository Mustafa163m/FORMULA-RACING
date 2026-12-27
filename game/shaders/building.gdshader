shader_type spatial;
// A Baghdad street front drawn from measurements in metres: brick or render,
// shop shutters and name boards on the ground floor, framed windows above.
// UV = (metres along the wall, metres above ground), UV2 = (seed, height).

uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float seed = floor(UV2.x + 0.5);
	// a wall that has modelled windows is only painted once they are out of range
	bool dressed = seed > 999.5;
	if (dressed) seed -= 1000.0;
	bool plain = dressed && length(VERTEX) < 150.0;
	float height = UV2.y;
	vec3 wall = COLOR.rgb;
	float dirt = texture(grain, UV * 0.23).r;
	float rough = 0.88;
	float metal = 0.0;
	vec3 glow = vec3(0.0);

	// yellow Baghdad brick on many houses; faded out before it can shimmer
	if (hash(vec2(seed, 3.0)) < 0.45) {
		float row = floor(UV.y / 0.085);
		vec2 cell = vec2((UV.x + mod(row, 2.0) * 0.12) / 0.24, UV.y / 0.085);
		vec2 f = fract(cell);
		float near_enough = 1.0 - smoothstep(0.015, 0.05, max(fwidth(UV.x), fwidth(UV.y)));
		float mortar = max(step(f.x, 0.06), step(f.y, 0.14));
		float tone = hash(floor(cell) + seed) * 0.28 - 0.14;
		wall = mix(wall, mix(wall * (1.0 + tone), wall * 0.66, mortar), near_enough);
	}
	wall *= 0.74 + dirt * 0.5;
	// rain and dust streak down from the parapet, splashes darken the foot
	wall *= 1.0 - 0.16 * smoothstep(height - 2.2, height, UV.y) * hash(vec2(floor(UV.x * 2.3), seed));
	wall *= 0.8 + 0.2 * smoothstep(0.0, 0.7, UV.y);
	vec3 base = wall;

	float floor_no = floor(UV.y / 3.3);
	vec2 in_floor = vec2(fract(UV.x / 3.1), fract(UV.y / 3.3));
	float bay = floor(UV.x / 3.1);
	float roll = hash(vec2(bay + seed * 7.0, floor_no));

	if (UV.y > height - 0.75) {
		base = wall * (UV.y > height - 0.12 ? 1.18 : 0.93);
	} else if (plain) {
	} else if (floor_no < 0.5) {
		if (hash(vec2(seed, 9.0)) < 0.55) {
			vec3 boards[5] = {vec3(0.05, 0.16, 0.42), vec3(0.45, 0.05, 0.04), vec3(0.04, 0.27, 0.14), vec3(0.62, 0.4, 0.03), vec3(0.72, 0.72, 0.7)};
			if (in_floor.y > 0.76 && in_floor.y < 0.97 && in_floor.x > 0.03 && in_floor.x < 0.97) {
				int c = int(roll * 5.0);
				base = boards[c];
				// lettering, seen as a row of light strokes
				float stroke = step(0.45, hash(vec2(floor(UV.x * 9.0), seed + bay)));
				if (in_floor.y > 0.82 && in_floor.y < 0.91 && in_floor.x > 0.12 && in_floor.x < 0.88)
					base = mix(base, vec3(0.9), stroke * 0.85);
				glow = base * night * 0.9;
				rough = 0.5;
			} else if (in_floor.x > 0.08 && in_floor.x < 0.92 && in_floor.y < 0.72) {
				if (roll < 0.55) {
					float slat = 0.82 + 0.18 * step(0.5, fract(UV.y * 9.0));
					base = mix(vec3(0.3, 0.32, 0.34), boards[int(hash(vec2(seed, bay)) * 5.0)], 0.35) * slat;
					rough = 0.45;
					metal = 0.5;
				} else {
					base = vec3(0.035, 0.05, 0.06);
					rough = 0.07;
					metal = 0.4;
					glow = vec3(1.0, 0.82, 0.55) * night * 0.55;
					if (fract(UV.x * 1.3) < 0.04) base = vec3(0.4);
				}
			}
		} else if (in_floor.x > 0.34 && in_floor.x < 0.66 && in_floor.y < 0.66 && mod(bay, 3.0) < 0.5) {
			base = mix(vec3(0.16, 0.08, 0.04), vec3(0.05, 0.12, 0.1), step(0.5, hash(vec2(seed, 4.0))));
			base *= 0.8 + 0.2 * step(0.5, fract(UV.x * 7.0));
			rough = 0.5;
		}
	} else {
		// slab edge between floors
		if (in_floor.y < 0.05) base = wall * 0.62;
		float frame_x = step(0.22, in_floor.x) * step(in_floor.x, 0.78);
		float frame_y = step(0.26, in_floor.y) * step(in_floor.y, 0.8);
		if (frame_x * frame_y > 0.5 && roll < 0.86) {
			vec2 pane = vec2((in_floor.x - 0.22) / 0.56, (in_floor.y - 0.26) / 0.54);
			bool frame = pane.x < 0.06 || pane.x > 0.94 || pane.y < 0.07 || pane.y > 0.93 || abs(pane.x - 0.5) < 0.03;
			if (frame) {
				base = vec3(0.55, 0.55, 0.52) * (hash(vec2(seed, 5.0)) < 0.5 ? 1.0 : 0.3);
			} else {
				base = mix(vec3(0.02, 0.035, 0.055), vec3(0.09, 0.11, 0.13), pane.y);
				rough = 0.05;
				metal = 0.55;
				glow = vec3(1.0, 0.78, 0.45) * night * step(0.72, hash(vec2(roll, seed))) * 0.8;
			}
		} else if (frame_x > 0.5 && in_floor.y > 0.21 && in_floor.y <= 0.26 && roll < 0.86) {
			base = wall * 1.25;
		}
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow;
}
