shader_type spatial;
// Дощатый пол. Узор строится по локальным координатам вершин, поэтому
// отражённая копия зала в зеркале получает точно такой же рисунок.
render_mode diffuse_burley;

uniform vec3 color_a : source_color = vec3(0.56, 0.39, 0.23);
uniform vec3 color_b : source_color = vec3(0.43, 0.28, 0.16);
uniform float plank_w = 0.18;
uniform float plank_l = 3.6;
uniform float gap_dark = 0.55;
uniform bool along_x = false;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 q = along_x ? vec2(lp.z, lp.x) : vec2(lp.x, lp.z);
	float px = q.x / plank_w;
	float row = floor(px);
	float off = hash(vec2(row, 3.0)) * plank_l;
	float pz = (q.y + off) / plank_l;
	float col = floor(pz);
	float h = hash(vec2(row, col));
	vec3 base = mix(color_a, color_b, h * 0.75);
	float grain = sin(q.y * 34.0 + sin(q.x * 9.0 + h * 20.0) * 2.5 + h * 30.0) * 0.5 + 0.5;
	base *= 0.88 + 0.14 * grain;
	float wx = max(fwidth(px) * 1.5, 0.02);
	float wz = max(fwidth(pz) * 1.5, 0.003);
	float gx = smoothstep(0.0, wx, fract(px)) * smoothstep(1.0, 1.0 - wx, fract(px));
	float gz = smoothstep(0.0, wz, fract(pz)) * smoothstep(1.0, 1.0 - wz, fract(pz));
	base *= mix(gap_dark, 1.0, gx * gz);
	ALBEDO = base;
	ROUGHNESS = 0.42 + 0.2 * h;
	SPECULAR = 0.45;
}
