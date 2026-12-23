shader_type spatial;
// Gray-box surface with a world-space grid: 1 m lines, stronger every 5 m. The grid makes speed
// and distance readable.

uniform vec3 base_color : source_color = vec3(0.45);
uniform vec3 line_color : source_color = vec3(0.8);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float grid(vec2 at, float spacing, float width) {
	vec2 cell = at / spacing;
	vec2 blur = fwidth(cell);
	vec2 distance_to_line = abs(fract(cell - 0.5) - 0.5);
	vec2 line = 1.0 - smoothstep(vec2(width / spacing), vec2(width / spacing) + blur * 1.5, distance_to_line);
	// Fade out before the lines become noise.
	return max(line.x, line.y) * (1.0 - smoothstep(0.2, 0.6, max(blur.x, blur.y)));
}

void fragment() {
	vec3 weight = abs(world_normal);
	vec2 at = world_position.xz;
	if (weight.x > weight.y && weight.x > weight.z) {
		at = world_position.zy;
	} else if (weight.z > weight.y) {
		at = world_position.xy;
	}
	float line = max(grid(at, 1.0, 0.012) * 0.13, grid(at, 5.0, 0.035) * 0.4);
	ALBEDO = mix(base_color, line_color, line);
	ROUGHNESS = 0.9;
}
