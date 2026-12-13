shader_type canvas_item;
// Nebulosa de fondo: ruido fBm con deformación de dominio, en alta resolución.
// La mueve la cámara (parallax lento) y cambia de paleta con la etapa (ver fondo.gd).

uniform vec2 tam = vec2(640.0, 360.0);
uniform vec2 cam = vec2(0.0);
uniform float t = 0.0;
uniform vec3 base : source_color = vec3(0.03, 0.03, 0.08);
uniform vec3 neb_a : source_color = vec3(0.23, 0.11, 0.43);
uniform vec3 neb_b : source_color = vec3(0.12, 0.37, 0.63);
uniform float intensidad = 1.0;
uniform int octavas = 5;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 6; k++) {
		if (k >= octavas) break;
		v += a * ruido(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 px = UV * tam;
	vec2 p = (px + cam) / 230.0;
	vec2 q = vec2(fbm(p + vec2(t * 0.012, 0.0)), fbm(p + vec2(5.2, 1.3 - t * 0.008)));
	float n = fbm(p + 1.7 * q);
	float n2 = fbm(p * 1.6 + 2.2 * q + vec2(3.1, 7.7));
	vec3 col = base;
	col = mix(col, neb_a, smoothstep(0.38, 0.9, n) * 0.9 * intensidad);
	col = mix(col, neb_b, smoothstep(0.5, 0.95, n2) * 0.65 * intensidad);
	// filamentos brillantes donde se cruzan las dos nubes
	col += neb_b * pow(smoothstep(0.42, 0.8, n * n2 * 1.7), 3.0) * 0.45 * intensidad;
	// franjas de polvo oscuro
	col *= 0.7 + 0.3 * smoothstep(0.25, 0.65, fbm(p * 2.6 + q * 2.0 + vec2(9.0)));
	// viñeta: centra la mirada en la nave
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * 0.85;
	COLOR = vec4(col, 1.0);
}
