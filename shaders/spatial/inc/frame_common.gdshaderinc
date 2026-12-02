// Estrutura de casa de madeira ("wood-frame" americana, FR12 da escala EF) desenhada no
// shader das peças: montantes, caibros, chapas, isolante, gesso e o acabamento de dentro.
// Nada disso é geometria nem física: a peça continua a caixa de sempre. Inclua depois de
// box_common.gdshaderinc.
//
// Medidas de obra (polegadas convertidas): montante 2×6 (38 × 140 mm) a cada 16" (406 mm),
// caibro 2×6 a cada 24" (610 mm), chapa de OSB de 12 mm, gesso de 12,7 mm, placas de
// 4 × 8 pés (1,22 × 2,44 m).

const float STUD_GAP = 0.406;
const float STUD_W = 0.038;
const float RAFTER_GAP = 0.61;
const float SHEET_W = 1.22;
const float SIDING_T = 0.02;    // revestimento de fora
const float OSB_T = 0.012;
const float DRYWALL_T = 0.013;

// Madeira serrada nova (pinho, SPF): mais clara e mais limpa que `raw_wood`.
vec3 lumber(float along, float across, float seed) {
	float grain = texture(wind_noise, vec3(along * 0.3, across * 9.0, seed + 0.13)).a;
	float blotch = texture(wind_noise, vec3(along * 0.07, across * 0.5, seed + 0.61)).a;
	float g = clamp((grain - 0.5) * 2.4 + 0.5 + (blotch - 0.5) * 0.8, 0.0, 1.0);
	return mix(vec3(0.46, 0.34, 0.19), vec3(0.74, 0.6, 0.38), g);
}

// Topo da madeira (o corte atravessado ao veio): mais escuro, com anéis.
vec3 end_grain(vec2 p, float seed) {
	float r = length(p - vec2(0.05, -0.12) * (0.5 + hash11(seed)));
	float ring = 0.5 + 0.5 * sin(r * 260.0 + texture(wind_noise, vec3(p * 4.0, seed)).a * 6.0);
	return mix(vec3(0.34, 0.24, 0.13), vec3(0.52, 0.4, 0.24), ring);
}

// Chapa de OSB (lascas de madeira prensadas).
vec3 osb(vec2 p, float seed) {
	float flake = texture(wind_noise, vec3(p * 1.7, seed)).a;
	float big = texture(wind_noise, vec3(p * 0.3, seed + 0.5)).a;
	return mix(vec3(0.36, 0.27, 0.15), vec3(0.64, 0.51, 0.31), clamp((flake - 0.5) * 2.5 + big, 0.0, 1.0));
}

// Manta de lã de vidro entre os montantes (amarela, fofa).
vec3 insulation(vec2 p, float seed) {
	float fluff = texture(wind_noise, vec3(p * 3.0, seed + 0.3)).a;
	float fiber = texture(wind_noise, vec3(p.x * 11.0, p.y * 2.0, seed + 0.7)).a;
	return vec3(0.84, 0.69, 0.38) * (0.66 + 0.4 * fluff) * (0.88 + 0.18 * fiber);
}

// Distância (m) do ponto `u` (medido ao longo da parede) ao eixo do montante mais próximo.
float stud_dist(float u, float gap) {
	return abs(u - round(u / gap) * gap);
}

// Moldura vista pelo lado aberto (o verso da empena, a face de baixo do telhado): peças
// de largura `w` a cada `gap` metros ao longo de u, com `depth` metros até a chapa do
// fundo. `u0` é o ponto da face; `slope` é quanto u anda por metro de profundidade ao
// longo do raio da câmera. É um "parallax" exato para essas tiras, sem amostrar nada.
// Devolve (tipo, profundidade, u no ponto visto): tipo 0 = face da peça, 1 = lado da
// peça, 2 = chapa do fundo.
vec3 frame_hit(float u0, float slope, float depth, float gap, float w) {
	float c = round(u0 / gap) * gap;
	if (abs(u0 - c) < w * 0.5) {
		return vec3(0.0, 0.0, u0);
	}
	float u1 = u0 + slope * depth;
	if (abs(slope) > 1.0e-4) {
		float edge = slope > 0.0 ? ceil((u0 + w * 0.5) / gap) * gap - w * 0.5 : floor((u0 - w * 0.5) / gap) * gap + w * 0.5;
		float du = edge - u0;
		if (abs(du) < abs(u1 - u0)) {
			return vec3(1.0, du / slope, edge);
		}
	}
	return vec3(2.0, depth, u1);
}

// Cor de uma moldura vista pelo lado aberto (ver frame_hit). `v0`/`v_slope`: a outra
// coordenada da face e quanto ela anda por metro de profundidade (para o desenho da
// chapa). `back`: 0 = OSB · 1 = verso de chapa metálica · 2 = verso de tábuas.
// `n_face` é a normal da face (espaço do objeto) e `u_axis` o eixo de u; devolve a cor e
// escreve a normal e a oclusão.
vec3 frame_look(vec3 hit, float v0, float v_slope, float depth, float gap, float w, int back, float seed,
		vec3 n_face, vec3 u_axis, float slope, inout vec3 n_obj, inout float ao) {
	float v = v0 + v_slope * hit.y;
	if (hit.x < 0.5) {
		// face da peça: veio ao longo de v, um tom por peça
		float id = round(hit.z / gap);
		vec3 c = lumber(v, hit.z * 3.0, seed + hash11(id) * 0.3);
		// bordas arredondadas da peça (o 2× aplainado)
		float edge = 1.0 - smoothstep(0.0, 0.006, w * 0.5 - abs(hit.z - id * gap));
		n_obj = normalize(n_face + u_axis * sign(hit.z - id * gap) * edge * 0.8);
		return c * 0.92;
	}
	if (hit.x < 1.5) {
		// lado da peça, olhando para o vão: mais escuro quanto mais fundo
		n_obj = -u_axis * sign(slope);
		ao *= mix(1.0, 0.55, hit.y / depth);
		return lumber(v, hit.y * 3.0, seed + 0.4) * 0.8;
	}
	// chapa do fundo: sombra junto das peças e no fundo do vão
	float gap_d = stud_dist(hit.z, gap) - w * 0.5;
	ao *= mix(0.45, 1.0, smoothstep(0.0, depth * 0.9, gap_d)) * 0.8;
	vec3 c;
	if (back == 1) {
		c = vec3(0.42, 0.43, 0.44) * (0.85 + 0.3 * texture(wind_noise, vec3(hit.z * 0.4, v * 0.2, seed)).a);
	} else if (back == 2) {
		c = raw_wood(v, hit.z, seed + 0.2) * 0.85;
	} else {
		c = osb(vec2(hit.z, v), seed);
		// pregos da chapa sobre as peças e a emenda das placas de 1,22 m
		c *= mix(1.0, 0.55, 1.0 - smoothstep(0.002, 0.006, abs(fract(hit.z / SHEET_W + 0.5) - 0.5) * SHEET_W));
	}
	n_obj = n_face;
	return c;
}

// distância com sinal até a borda de um retângulo centrado (negativa por dentro)
float rect_sd(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return max(d.x, d.y);
}

// Acabamento de dentro de uma parede: gesso pintado com as juntas das placas, rodapé,
// tomadas, interruptores e quadros. `u` ao longo da parede, `h` altura do piso, `wall_h`
// o pé-direito. `opening` (centro u, centro h, meia-largura, meia-altura; meia-altura
// negativa = porta; meia-largura zero = nada) é a janela ou a porta do painel, vista por
// dentro: o vidro aparece claro (é a luz de fora) e a porta, pintada de branco.
vec3 interior_finish(float u, float h, float wall_h, vec3 paint, float seed, vec4 opening, vec3 n_face, vec3 u_axis,
		inout vec3 n_obj, inout float rough, inout float spec, inout float ao) {
	float mott = noise_c(vec3(u * 0.21, h * 0.21, seed + 0.17), 2.0);
	vec3 c = paint * (0.93 + 0.1 * mott);
	// juntas das placas de 1,22 m, emassadas e pintadas: quase não se veem
	float seam = 1.0 - smoothstep(0.004, 0.03, abs(fract(u / SHEET_W + 0.5) - 0.5) * SHEET_W);
	c *= 1.0 - 0.035 * seam;
	rough = 0.8;
	spec = 0.35;
	// cantos com o teto e com o piso
	ao *= mix(0.62, 1.0, smoothstep(0.0, 0.35, wall_h - h)) * mix(0.75, 1.0, smoothstep(0.0, 0.2, h));
	vec3 trim = vec3(0.86, 0.85, 0.8);
	bool hole = false;
	if (opening.z > 0.0) {
		vec2 q = vec2(u, h) - opening.xy;
		vec2 hs = vec2(opening.z, abs(opening.w));
		float sd = rect_sd(q, hs);
		if (sd < 0.07) {
			hole = true;
			if (sd > 0.0) {
				// guarnição em volta do vão, com o chanfro pegando luz
				c = trim * (0.92 + 0.08 * mott);
				n_obj = normalize(n_face + u_axis * sign(q.x) * (1.0 - smoothstep(0.0, 0.015, sd)) * 0.5);
				rough = 0.45;
			} else if (opening.w < 0.0) {
				// porta, pelo lado de dentro: folha branca de duas almofadas e maçaneta
				c = trim * 0.95;
				vec2 cell = vec2(hs.x - 0.11, hs.y * 0.5 - 0.1);
				vec2 pq = vec2(q.x, abs(q.y - 0.12) - hs.y * 0.45);
				float panel = rect_sd(pq, vec2(cell.x, hs.y * 0.38));
				c *= mix(1.0, 0.85, 1.0 - smoothstep(0.0, 0.012, abs(panel)));
				if (length(q - vec2(hs.x - 0.09, -0.08)) < 0.03) {
					c = vec3(0.55, 0.5, 0.36);
					rough = 0.3;
				}
				rough = min(rough, 0.5);
			} else {
				// vidro visto de dentro: a claridade de fora, com as travessas da guilhotina
				float bar = min(abs(q.y) - 0.03, hs.x > 0.5 ? abs(q.x) - 0.018 : 1.0);
				float frame = -sd - 0.06;
				if (min(bar, frame) < 0.0) {
					c = trim;
				} else {
					c = vec3(0.62, 0.64, 0.66) * mix(0.75, 1.0, q.y / hs.y * 0.5 + 0.5);
					rough = 0.05;
					spec = 0.9;
				}
			}
		}
	}
	if (!hole) {
		// rodapé de 9 cm com a quina de cima sombreada
		if (h < 0.09) {
			c = trim * (0.9 + 0.1 * mott) * mix(1.0, 0.7, smoothstep(0.075, 0.09, h));
			n_obj = normalize(n_face + vec3(0.0, 1.0, 0.0) * smoothstep(0.07, 0.09, h) * 0.8);
			rough = 0.45;
		}
		// tomada a 30 cm do piso em alguns vãos de montante, interruptor a 1,2 m
		float bay = floor(u / STUD_GAP);
		float pick = hash11(bay * 1.37 + seed * 31.0);
		if (pick < 0.16) {
			vec2 at = vec2((bay + 0.5) * STUD_GAP + 0.05, pick < 0.11 ? 0.32 : 1.2);
			vec2 q = vec2(u, h) - at;
			if (rect_sd(q, vec2(0.036, 0.058)) < 0.0) {
				c = vec3(0.88, 0.87, 0.84);
				bool slot = pick < 0.11 ? (abs(abs(q.y) - 0.022) < 0.009 && abs(abs(q.x) - 0.006) < 0.002)
					: (abs(q.y) < 0.014 && abs(q.x) < 0.005);
				if (slot) {
					c = vec3(0.12);
				}
				rough = 0.4;
			}
		}
		// quadros na parede (um a cada 1,7 m, às vezes)
		float slot_id = floor(u / 1.7);
		float hp = hash11(slot_id * 2.13 + seed * 17.0);
		if (hp < 0.32) {
			vec2 size = vec2(0.18 + 0.25 * hash11(slot_id + seed * 3.0), 0.14 + 0.18 * hash11(slot_id * 5.1 + seed));
			vec2 q = vec2(u, h) - vec2((slot_id + 0.5) * 1.7 + (hp - 0.16) * 2.0, 1.55 + 0.1 * hp);
			float sd = rect_sd(q, size);
			if (sd < 0.0) {
				if (sd > -0.03) {
					c = mix(vec3(0.18, 0.12, 0.07), vec3(0.75, 0.68, 0.5), step(0.6, hash11(slot_id + seed * 7.0)));
					rough = 0.5;
				} else {
					// a imagem: manchas de cor apagada
					vec3 tint = vec3(hash11(slot_id + 0.3 + seed), hash11(slot_id + 0.6 + seed), hash11(slot_id + 0.9 + seed));
					float paint_n = noise_c(vec3(q * 4.0, seed + slot_id * 0.1), 2.5);
					c = mix(vec3(0.22, 0.2, 0.17), mix(tint, vec3(0.5), 0.5) * 0.7, paint_n) * (0.8 + 0.4 * smoothstep(0.0, -size.y, q.y - size.y));
					rough = 0.3;
				}
			} else if (sd < 0.025 && q.y < 0.0) {
				// sombra do quadro na parede
				c *= mix(0.75, 1.0, sd / 0.025);
			}
		}
	}
	return c;
}

// Seção de uma parede de casa vista por uma borda (topo, pé ou corte). `d` é a
// profundidade a partir da face de fora (m); `thick` a espessura. `inner_side`: 0 parede
// externa (gesso por dentro, isolante no vão) · 1 empena (sem gesso: o sótão) · 2 parede
// interna (gesso dos dois lados, vão vazio). `plate`: a borda é de cima ou de baixo (a
// travessa da parede); senão `u` diz se o corte caiu num montante e `h` a altura.
vec3 wall_section(float d, float thick, int inner_side, bool plate, float u, float h, float wall_h,
		vec3 outer_color, float seed, inout float ao) {
	float out_t = inner_side == 2 ? DRYWALL_T : SIDING_T;
	float in_t = inner_side == 1 ? 0.0 : DRYWALL_T;
	if (d < out_t) {
		return inner_side == 2 ? vec3(0.86, 0.85, 0.8) : outer_color * 0.85;
	}
	if (inner_side != 2 && d < out_t + OSB_T) {
		return osb(vec2(u * 3.0, h * 3.0), seed) * 0.8;
	}
	if (d > thick - in_t) {
		// gesso: miolo branco entre as duas folhas de papel
		float paper = 1.0 - smoothstep(0.0008, 0.002, min(d - (thick - in_t), thick - d));
		return mix(vec3(0.88, 0.87, 0.83), vec3(0.62, 0.58, 0.5), paper);
	}
	if (plate) {
		// travessa de cima (dupla) ou de baixo: veio ao longo da parede
		return lumber(u, d, seed + 0.2);
	}
	if (stud_dist(u, STUD_GAP) < STUD_W * 0.5) {
		return lumber(h, d, seed + 0.3);
	}
	if (h < 0.038 || h > wall_h - 0.076) {
		return end_grain(vec2(d, h), seed);
	}
	ao *= 0.8;
	if (inner_side == 0) {
		return insulation(vec2(d * 2.0, h), seed);
	}
	// vão vazio: o verso das chapas, na sombra
	return vec3(0.16, 0.13, 0.1);
}
