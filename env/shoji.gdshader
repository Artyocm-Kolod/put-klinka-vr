shader_type spatial;
// Сёдзи: решётка из тонких реек на светящейся рисовой бумаге (мягкий свет
// из-за перегородок). Координаты — локальные (см. wood_floor.gdshader).
render_mode diffuse_burley;

uniform vec3 paper : source_color = vec3(0.93, 0.9, 0.82);
uniform vec3 frame : source_color = vec3(0.32, 0.22, 0.13);
uniform float glow = 0.55;
uniform float cell_w = 0.3;
uniform float cell_h = 0.26;
uniform bool along_z = false;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float u = (along_z ? lp.z : lp.x) / cell_w;
	float v = lp.y / cell_h;
	float wu = max(fwidth(u) * 1.2, 0.06);
	float wv = max(fwidth(v) * 1.2, 0.07);
	float bu = smoothstep(0.0, wu, fract(u)) * smoothstep(1.0, 1.0 - wu, fract(u));
	float bv = smoothstep(0.0, wv, fract(v)) * smoothstep(1.0, 1.0 - wv, fract(v));
	float is_paper = bu * bv;
	ALBEDO = mix(frame, paper, is_paper);
	EMISSION = paper * glow * is_paper;
	ROUGHNESS = 0.9;
}
