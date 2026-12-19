shader_type spatial;
// Рукоять катаны: шёлковая оплётка (цука-ито) ромбами поверх белой кожи ската
// (самэ). UV.x — доля длины рукояти, UV.y — доля окружности.
render_mode diffuse_burley;

uniform vec3 ito_color : source_color = vec3(0.07, 0.07, 0.09);
uniform vec3 same_color : source_color = vec3(0.86, 0.84, 0.78);
uniform float crossings = 9.0;

void fragment() {
	float a = UV.x * crossings;
	float b = UV.y * 2.0;
	float d1 = abs(fract(a + b) - 0.5);
	float d2 = abs(fract(a - b) - 0.5);
	// окна самэ в форме ромбов между перекрестьями оплётки
	float window = (1.0 - smoothstep(0.17, 0.2, d1 + d2 - 0.36)) * step(0.36, d1 + d2);
	float weave = 0.85 + 0.15 * sin((a + b) * 40.0);
	vec3 col = mix(ito_color * weave, same_color, window);
	ALBEDO = col;
	ROUGHNESS = mix(0.75, 0.5, window);
	METALLIC = 0.0;
}
