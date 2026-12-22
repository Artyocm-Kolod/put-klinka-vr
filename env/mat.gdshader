shader_type spatial;
render_mode cull_back;
// Свёрнутый татами-омотэ: солома вдоль рулона, обвязка, на срезе — слои.
uniform bool cut_face = false;
varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() { lp = VERTEX; }

void fragment() {
	vec3 col;
	if (cut_face) {
		float r = length(lp.xz);
		float a = atan(lp.z, lp.x);
		float ring = fract(r * 170.0 + a / 6.28318);
		float straw = hash(floor(vec2(a * 40.0 * r * 20.0, r * 170.0)));
		col = mix(vec3(0.80, 0.72, 0.45), vec3(0.55, 0.47, 0.24), smoothstep(0.75, 1.0, ring) * 0.8);
		col *= 0.85 + 0.25 * straw;
	} else {
		float a = atan(lp.z, lp.x) * 14.0;
		float fib = hash(vec2(floor(a * 6.0), floor(lp.y * 9.0)));
		float weave = 0.5 + 0.5 * sin(lp.y * 520.0 + floor(a * 6.0) * 3.1416);
		col = mix(vec3(0.62, 0.57, 0.31), vec3(0.76, 0.70, 0.42), fib);
		col *= 0.88 + 0.12 * weave;
		// верёвочная обвязка через каждые 18 см
		float band = abs(fract(lp.y / 0.18) - 0.5) * 0.18;
		col = mix(vec3(0.45, 0.36, 0.2), col, smoothstep(0.003, 0.005, band));
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
