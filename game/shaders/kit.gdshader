shader_type spatial;
// The Blender street-front pieces: colour per vertex, alpha 0 marks glass.

uniform float night = 0.0;

varying flat float lit;

void vertex() {
	lit = step(0.7, fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453));
}

void fragment() {
	float glass = 1.0 - step(0.5, COLOR.a);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(0.82, 0.08, glass);
	METALLIC = glass * 0.6;
	EMISSION = vec3(1.0, 0.76, 0.42) * glass * lit * night * 0.7;
}
