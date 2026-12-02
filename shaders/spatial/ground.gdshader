// Chão do vilarejo: grama, ruas de asfalto em cruz, acostamento de terra e trilhas,
// tudo procedural em coordenadas do mundo.
//
// Sem repetição visível: o ruído é uma textura periódica de 64³, então cada camada usa
// uma escala que não é múltipla das outras, um giro próprio e uma fatia própria da
// textura. A repetição de cada uma (de 1,3 m a 613 m) nunca coincide com a das demais.
//
// A grama escurece e "deita" onde o vento é forte (amostra o campo de velocidade da
// simulação) e a luz direta some sob o funil e a nuvem de detritos (wind_shadow).
shader_type spatial;
render_mode cull_back;

#include "inc/vortex_common.gdshaderinc"
// rastro do tornado: quanto de sujeira ficou em cada lugar (0..1), 4 m por texel sobre a caixa
// da simulação (GroundLitter, atualizado pela sonda; só sobe)
global uniform sampler2D ground_litter : filter_linear, repeat_disable;

uniform float road_half = 3.6;
uniform float verge = 1.6;

varying vec3 world_pos;
varying vec2 vol;

vec2 spin(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

float layer(vec2 p, float scale, float angle, float slice) {
	return texture(wind_noise, vec3(spin(p, angle) / scale, slice)).a;
}

float stretch(float v, float gain) {
	return clamp((v - 0.5) * gain + 0.5, 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(VERTEX);
	// detalhe menor que o pixel some com a distância (senão vira chuvisco)
	float near = 1.0 - smoothstep(25.0, 110.0, dist);
	// Tamanho do pixel no chão (m), pelas derivadas: cresce com a distância e com o ângulo
	// rasante. O ruído é uma textura 3D sem mipmaps; uma camada cujo detalhe fica menor que
	// alguns pixels vira serrilhado e, de longe e do alto, um padrão de grade. Cada camada vai
	// para a média (0,5) antes disso, e as bordas recortadas (manchas de terra) se alargam.
	// (média geométrica dos dois eixos: o filtro anisotrópico da textura já cuida do eixo
	// rasante; com o maior dos dois o gramado de perto ficava borrado)
	float foot = sqrt(length(dFdx(p)) * length(dFdy(p)));

	float macro = stretch(layer(p, 613.0, 0.6, 0.13), 3.2);
	float meso = stretch(layer(p, 157.0, 1.9, 0.41), 3.0);
	float mid = stretch(layer(p, 37.3, 2.7, 0.77), 2.6);
	float fine = stretch(layer(p, 7.9, 0.3, 0.29), 2.4);
	// a textura tem 64 texels por período: o detalhe some entre ~1,5 e ~0,5 texel por pixel
	mid = mix(mid, 0.5, smoothstep(37.3 / 100.0, 37.3 / 35.0, foot));
	fine = mix(fine, 0.5, smoothstep(7.9 / 100.0, 7.9 / 35.0, foot));
	// largura extra das passagens recortadas (manchas de terra, trilhas) longe da câmera
	float blur = clamp(foot * 0.04, 0.0, 0.12);
	// (as camadas que só aparecem de perto, ou só no asfalto, ficam atrás de um `if`: o
	// chão cobre a tela quase toda e cada leitura de textura a menos conta)
	float micro = 0.5;
	if (near > 0.0) {
		// cada uma vai para a média antes de o texel ficar menor que o pixel (os arcos em volta
		// da câmera, no gramado a 20-100 m, eram serrilhado delas)
		micro = mix(layer(p, 1.31, 1.1, 0.55), 0.5, smoothstep(1.31 / 100.0, 1.31 / 35.0, foot)) * 0.5
			+ mix(layer(p, 0.37, 2.3, 0.83), 0.5, smoothstep(0.37 / 100.0, 0.37 / 35.0, foot)) * 0.5;
	}

	// ---- ruas: uma ao longo de x (z = 0) e outra ao longo de z (x = 0), só no vilarejo ----
	float dx = abs(p.y);
	float dz = abs(p.x);
	float in_town = 1.0 - smoothstep(116.0, 126.0, max(abs(p.x), abs(p.y)) + (mid - 0.5) * 6.0);
	float d_road = min(dx, dz);
	// borda do asfalto roída e acostamento de largura irregular
	float edge = d_road + (fine - 0.5) * 0.35 + (micro - 0.5) * 0.12;
	float road = (1.0 - smoothstep(road_half - 0.06, road_half + 0.06, edge)) * in_town;
	float shoulder_w = verge * (0.35 + 1.5 * mid) + (fine - 0.5) * 0.8;
	float dirt = (1.0 - smoothstep(road_half + shoulder_w * 0.35, road_half + shoulder_w, d_road)) * in_town;

	// ---- grama ----
	float lush = macro * 0.45 + meso * 0.35 + mid * 0.2;
	vec3 grass = mix(vec3(0.062, 0.115, 0.04), vec3(0.165, 0.215, 0.07), smoothstep(0.25, 0.75, lush));
	// touceiras secas e manchas de trevo mais escuro
	float dry = smoothstep(0.5, 0.8, meso * 0.5 + fine * 0.5) * (0.4 + 0.6 * macro);
	grass = mix(grass, vec3(0.215, 0.23, 0.105), dry * 0.4);
	grass = mix(grass, vec3(0.05, 0.11, 0.045), smoothstep(0.62, 0.8, fine * 0.6 + (1.0 - mid) * 0.4) * 0.5);
	grass *= 0.7 + 0.6 * mix(0.5, stretch(micro, 2.5), near);

	// ---- terra: falhas no gramado, trilhas de passagem e o acostamento ----
	// De longe a mancha de terra é grama rala com terra, não um recorte: a borda alarga e
	// a mistura cai (o detalhe que a separava da grama já não se resolve).
	float far = smoothstep(60.0, 400.0, dist);
	float bare = smoothstep(0.76 - blur, 0.9 + blur, mid * 0.5 + (1.0 - macro) * 0.3 + fine * 0.2);
	// trilha: curva de nível do ruído médio, interrompida aqui e ali
	float trail = (1.0 - smoothstep(0.004, 0.013 + blur * 0.3, abs(meso - 0.46))) * smoothstep(0.4, 0.6, mid) * in_town;
	float soil_mix = max(max(bare * mix(0.7, 0.45, far), trail * 0.6), dirt);
	// terra seca, um pouco mais escura que antes: as manchas de longe saltavam como recortes claros
	vec3 soil = mix(vec3(0.15, 0.115, 0.08), vec3(0.235, 0.19, 0.135), fine);
	soil *= 0.85 + 0.3 * mix(0.5, micro, near);
	// cascalho claro no acostamento
	if (dirt * near > 0.0) {
		float gravel = smoothstep(0.6, 0.72, layer(p, 0.47, 0.9, 0.9)) * near * dirt;
		soil = mix(soil, vec3(0.42, 0.4, 0.36), gravel * 0.7);
	}

	// ---- vento junto ao chão: a grama deitada mostra o lado claro, em faixas que andam ----
	vec3 uvw = (vec3(world_pos.x, 1.5, world_pos.z) - wind_box_min) / wind_box_size;
	vec3 wind = texture(wind_vel, uvw).xyz;
	float speed = length(wind.xz);
	vec2 dir = wind.xz / max(speed, 0.01);
	float wave = texture(wind_noise, vec3((p - dir * wind_time * speed * 0.35) / 17.0, 0.5)).a;
	float flat_grass = smoothstep(8.0, 45.0, speed) * smoothstep(0.35, 0.75, wave);
	grass = mix(grass, vec3(0.31, 0.355, 0.165), flat_grass * 0.55);

	// ---- asfalto ----
	vec3 asphalt = vec3(0.1);
	float wheel = 0.0;
	if (road > 0.0) {
		float agg = layer(p, 0.37, 0.5, 0.21);
		asphalt = mix(vec3(0.07, 0.07, 0.075), vec3(0.125, 0.125, 0.125), fine * 0.6 + mid * 0.4);
		asphalt *= 0.8 + 0.4 * mix(0.5, agg, near);
		// trilhas de roda mais claras e polidas (duas por faixa)
		float lane = abs(d_road - 1.8);
		wheel = (1.0 - smoothstep(0.25, 0.55, abs(lane - 0.75))) * (0.5 + 0.5 * mid);
		asphalt *= 1.0 + 0.22 * wheel;
		// trincas: curvas de nível de um ruído fino, e remendos mais escuros
		float crack = (1.0 - smoothstep(0.001, 0.005, abs(layer(p, 11.3, 2.2, 0.63) - 0.5))) * smoothstep(0.5, 0.65, mid) * near;
		asphalt *= 1.0 - 0.45 * crack;
		asphalt *= 1.0 - 0.3 * smoothstep(0.68, 0.74, layer(p, 23.0, 1.4, 0.05));
		// faixa central tracejada, gasta
		float dash_x = (1.0 - smoothstep(0.07, 0.1, dx)) * step(0.5, fract(p.x / 6.0)) * step(road_half + 2.0, dz);
		float dash_z = (1.0 - smoothstep(0.07, 0.1, dz)) * step(0.5, fract(p.y / 6.0)) * step(road_half + 2.0, dx);
		float paint = max(dash_x, dash_z) * smoothstep(0.25, 0.6, fine + agg * 0.4);
		asphalt = mix(asphalt, vec3(0.6, 0.53, 0.22), paint * 0.85);
		// terra arrastada para cima do asfalto junto à borda
		asphalt = mix(asphalt, soil * 0.8, smoothstep(road_half - 0.9, road_half, edge) * 0.5 * fine);
	}

	vec3 col = mix(grass, soil, soil_mix);
	col = mix(col, asphalt, road);

	// ---- rastro: onde o vento forte passou o chão fica sujo (terra arrastada, grama arrancada,
	// lama de folha moída). Em manchas, pelo ruído médio e fino; no asfalto, uma película.
	vec2 luv = (p - wind_box_min.xz) / wind_box_size.xz;
	float litter = 0.0;
	if (all(greaterThan(luv, vec2(0.0))) && all(lessThan(luv, vec2(1.0)))) {
		litter = texture(ground_litter, luv).r;
	}
	if (litter > 0.0) {
		float patchy = smoothstep(0.35, 0.75, litter * 0.9 + (fine - 0.5) * 0.9 + (micro - 0.5) * 0.6 * near + (mid - 0.5) * 0.5);
		vec3 muck = mix(vec3(0.115, 0.09, 0.06), vec3(0.22, 0.18, 0.12), mix(0.5, micro, near));
		col = mix(col, muck, patchy * mix(0.5, 0.3, road));
		soil_mix = max(soil_mix, patchy * 0.5 * (1.0 - road));
	}

	// relevo: a grama e a terra são ásperas, o asfalto é liso
	vec3 n_world = vec3(0.0, 1.0, 0.0);
	if (near > 0.0) {
		vec3 nv = texture(wind_noise, vec3(spin(p, 0.8) / 0.53, 0.2)).rgb - 0.5;
		float rough_n = mix(0.9, 0.2, road) * near * (1.0 - smoothstep(0.53 / 100.0, 0.53 / 35.0, foot));
		n_world = normalize(vec3(nv.x * rough_n, 1.0, nv.z * rough_n));
	}
	// grama deitada: a normal vira para onde o vento empurra
	n_world = normalize(n_world + vec3(dir.x, 0.0, dir.y) * flat_grass * 0.35 * (1.0 - road));

	// ---- chuva: o chão molhado escurece e brilha (rain_wet: 0 seco .. 1 encharcado) ----
	// O asfalto molha primeiro e junta lâmina d'água nas partes baixas (o ruído médio faz as
	// vezes do relevo); a terra vira lama escura; a grama só perde um pouco de aspereza.
	float wet = rain_wet;
	float sheet = wet * smoothstep(0.35, 0.75, mid * 0.6 + meso * 0.4 + (1.0 - wet) * 0.3);
	float wet_road = road * wet;
	float wet_soil = soil_mix * (1.0 - road) * wet;
	col *= 1.0 - 0.42 * wet_road - 0.38 * wet_soil - 0.12 * wet * (1.0 - road) * (1.0 - soil_mix);
	// a lâmina d'água alisa o relevo fino
	n_world = normalize(mix(n_world, vec3(0.0, 1.0, 0.0), 0.8 * sheet * road));

	vol = volume_shadow(world_pos);
	ALBEDO = col;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n_world);
	float rough = mix(0.95, 0.78 - 0.1 * wheel, road);
	rough = mix(rough, mix(0.34, 0.07, sheet), wet_road);
	rough = mix(rough, 0.45, wet_soil);
	rough -= 0.15 * wet * (1.0 - road) * (1.0 - soil_mix);
	ROUGHNESS = rough;
	SPECULAR = mix(mix(0.2, 0.35, road), 0.5, max(wet_road, wet_soil));
	AO = mix(1.0, vol.y, 0.6);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * vol.x;
	// brilho raso do asfalto polido contra o sol baixo
	vec3 h = normalize(LIGHT + VIEW);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 40.0) * (1.0 - ROUGHNESS) * 0.6;
	SPECULAR_LIGHT += spec * ndl * ATTENUATION * LIGHT_COLOR / PI * vol.x;
}
