shader_type spatial;
// Клинок катаны: полированная сталь (дзи), матовая полоса закалки (хамон)
// с волнистой границей, светлое лезвие (ха), тёмная зеркальная синоги-дзи.
// UV.x — доля длины клинка (0 у хабаки, 1 у острия), UV.y — доля ширины
// от лезвия (0) к обуху (1).
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 ji_color : source_color = vec3(0.56, 0.58, 0.62);
uniform vec3 hamon_color : source_color = vec3(0.86, 0.87, 0.88);
uniform vec3 edge_color : source_color = vec3(0.97, 0.97, 0.98);
uniform float hamon_base = 0.30;
uniform float hamon_amp = 0.05;
uniform float hamon_freq = 26.0;
uniform float shinogi_line = 0.72;
uniform float metallic_amount = 0.92;
uniform bool wooden = false;
uniform vec3 wood_light : source_color = vec3(0.78, 0.6, 0.38);
uniform vec3 wood_dark : source_color = vec3(0.55, 0.38, 0.22);
uniform float glow = 0.0;          // подсветка при правильном ударе
uniform vec3 glow_color : source_color = vec3(0.3, 0.8, 1.0);

void fragment() {
	float along = UV.x;
	float across = UV.y;
	if (wooden) {
		float grain = sin(along * 220.0 + sin(across * 9.0) * 2.0 + sin(along * 13.0) * 3.0);
		float g = smoothstep(-0.2, 1.0, grain);
		ALBEDO = mix(wood_light, wood_dark, g * 0.55);
		ROUGHNESS = 0.55;
		METALLIC = 0.0;
	} else {
		float wave = hamon_base
			+ hamon_amp * (0.6 * sin(along * hamon_freq) + 0.4 * sin(along * hamon_freq * 2.37 + 1.7));
		// боси: у острия линия закалки уходит к обуху
		wave = mix(wave, 0.55, smoothstep(0.93, 1.0, along));
		float ji = smoothstep(wave - 0.02, wave + 0.012, across);
		vec3 col = mix(hamon_color, ji_color, ji);
		float edge = 1.0 - smoothstep(0.0, 0.035, across);
		col = mix(col, edge_color, edge * 0.7);
		float shinogi = smoothstep(shinogi_line - 0.005, shinogi_line + 0.005, across);
		col = mix(col, ji_color * 0.72, shinogi);
		ALBEDO = col;
		METALLIC = metallic_amount;
		ROUGHNESS = mix(mix(0.34, 0.16, ji), 0.07, shinogi);
	}
	EMISSION = glow_color * glow;
}
