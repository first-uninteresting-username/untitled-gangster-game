shader_type canvas_item;
// Thin streaks that run outward at the screen edges. The middle always stays clear.

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float time = 0.0;
uniform float aspect = 1.78;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.545);
}

void fragment() {
	vec2 at = (UV - 0.5) * vec2(aspect, 1.0);
	float radius = length(at);
	float slices = 150.0;
	float slice = (atan(at.y, at.x) / TAU + 0.5) * slices;
	float id = floor(slice);
	float across = abs(fract(slice) - 0.5) * 2.0;
	// Each streak appears, runs outward and comes back elsewhere.
	float phase = time * (1.6 + hash(id) * 1.6) + hash(id + 7.0) * 10.0;
	float is_on = step(1.0 - 0.45 * strength, hash(id + floor(phase) * 13.0));
	float run = fract(phase);
	float inner = mix(0.85, 0.42, strength) + run * 0.35;
	float along = smoothstep(inner, inner + 0.25, radius);
	float shape = 1.0 - smoothstep(0.15, 0.6, across);
	COLOR = vec4(1.0, 0.97, 0.9, is_on * along * shape * (1.0 - run) * strength * 0.5);
}
