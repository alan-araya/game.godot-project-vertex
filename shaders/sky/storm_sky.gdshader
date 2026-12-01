// Céu de tempestade: zênite escuro cor de ardósia esverdeada, uma faixa clara junto ao
// horizonte (quente do lado do sol, fria do lado oposto) e o sol baixo como um clarão
// difuso, sem disco. É o céu "aberto atrás da tempestade" que recorta o funil.
//
// A camada de nuvem de verdade é desenhada pelo raymarch (volume_march.comp) por cima
// disto; aqui fica o que aparece além da borda dela e a luz ambiente da cena. Não usa
// TIME: o mapa de radiância é calculado uma vez só.
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.18, 0.205, 0.21);
uniform vec3 mid_color : source_color = vec3(0.3, 0.33, 0.33);
uniform vec3 horizon_warm : source_color = vec3(0.98, 0.86, 0.68);
uniform vec3 horizon_cool : source_color = vec3(0.44, 0.49, 0.52);
uniform vec3 ground_color : source_color = vec3(0.1, 0.11, 0.095);
uniform vec3 sun_color : source_color = vec3(1.0, 0.86, 0.68);
uniform vec3 sun_dir = vec3(-0.56, 0.33, 0.76);
uniform float energy = 1.0;

// Ondas somadas (0..1), periódicas no azimute: sem tabela de ruído e sem emenda em ±180°.
float waves(float az, float h, float seed) {
	float v = sin(az * 3.0 + h * 9.0 + seed) * 0.4
		+ sin(az * 7.0 - h * 23.0 + seed * 2.3) * 0.3
		+ sin(az * 13.0 + h * 41.0 + sin(az * 5.0 + seed) * 1.7) * 0.2
		+ sin(az * 29.0 - h * 67.0 + seed * 0.7) * 0.1;
	return v * 0.5 + 0.5;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sun = normalize(sun_dir);
	float h = max(d.y, 0.0);
	float az = atan(d.z, d.x);
	float toward = dot(normalize(d.xz + vec2(1.0e-5)), normalize(sun.xz)) * 0.5 + 0.5;

	// três camadas em altura: zênite, bojo médio da nuvem distante, faixa do horizonte
	float wide = exp(-h / 0.28);
	float band = exp(-h / 0.045);
	vec3 col = mix(zenith_color, mid_color, wide);
	vec3 horizon = mix(horizon_cool, horizon_warm, toward * toward);
	col = mix(col, horizon, band * (0.4 + 0.6 * toward));

	// estrias de nuvem distante: achatadas, mais densas longe do sol
	float streak = waves(az, h * 2.5, 1.3);
	float shelf = waves(az * 0.34, h * 0.4, 4.1);
	col *= 1.0 - 0.3 * smoothstep(0.5, 0.85, streak) * wide * (1.0 - 0.7 * band);
	col *= 0.88 + 0.24 * shelf;

	// sol baixo e difuso
	float mu = max(dot(d, sun), 0.0);
	col += sun_color * (pow(mu, 48.0) * 0.9 + pow(mu, 7.0) * 0.22) * (0.4 + 0.6 * wide);

	// abaixo do horizonte
	col = mix(col, ground_color, smoothstep(0.0, -0.05, d.y));
	COLOR = col * energy;
}
