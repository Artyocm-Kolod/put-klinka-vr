shader_type sky;
// «Небо» для отражений внутри зала: тёплый пол, светлые стены с полосой
// окон/сёдзи, тёмный потолок. Сам фон не виден — зал закрыт, — но металл
// клинка отражает эту картину, поэтому сталь выглядит как в настоящем зале.

uniform vec3 floor_color : source_color = vec3(0.36, 0.25, 0.15);
uniform vec3 wall_color : source_color = vec3(0.62, 0.58, 0.5);
uniform vec3 ceil_color : source_color = vec3(0.22, 0.18, 0.14);
uniform vec3 window_color : source_color = vec3(1.5, 1.45, 1.32);
uniform float windows = 6.0;
uniform float band_lo = 0.05;
uniform float band_hi = 0.38;

void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(floor_color, wall_color, smoothstep(-0.12, 0.0, y));
	c = mix(c, ceil_color, smoothstep(0.42, 0.6, y));
	float band = smoothstep(band_lo, band_lo + 0.03, y) * (1.0 - smoothstep(band_hi - 0.03, band_hi, y));
	float az = atan(EYEDIR.x, EYEDIR.z);
	float win = smoothstep(0.35, 0.4, fract(az * windows / 6.2831853)) * (1.0 - smoothstep(0.85, 0.9, fract(az * windows / 6.2831853)));
	c = mix(c, window_color, band * win);
	COLOR = c;
}
