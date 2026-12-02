// Janela ou porta desenhada numa caixa só (enfeite sem colisão preso ao painel).
//   janela: moldura, travessas (guilhotina de 2 × 2 vidros), vidro que reflete o céu,
//           cortina ou persiana por trás, sombra do rebaixo e, atrás de tudo, o cômodo
//           ("interior mapping": o raio da câmera atravessa o vão da parede e acha o piso,
//           o teto, as paredes e uma porta de um quarto de 3,8 × 3,6 m);
//   porta:  marco, folha de 6 almofadas com chanfro, as duas de cima em vidro, maçaneta.
// A face +z é a de fora; as outras são a moldura.
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"

uniform vec3 trim_color : source_color = vec3(0.9, 0.9, 0.86);
uniform vec3 leaf_color : source_color = vec3(0.3, 0.2, 0.14);
uniform bool door = false;
// 1 = vidro estilhaçado: sobra o vão escuro, com cacos presos à moldura
instance uniform float glass_broken = 0.0;
// 1 = o painel da janela se soltou (Piece.release): atrás do vão não há mais cômodo
instance uniform float detached = 0.0;
// Fatia de uma janela ou porta cuja peça quebrou em tábuas (Fracture.split_decor): meias-
// dimensões do enfeite inteiro (m). Com `piece_offset` (a posição da fatia dentro dele) o
// desenho continua de uma fatia para a outra. Zero = enfeite inteiro.
instance uniform vec3 piece_whole = vec3(0.0);

// distância (com sinal) até a borda de um retângulo centrado: negativa por dentro
float box_sd(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return max(d.x, d.y);
}

// Cômodo atrás do vidro. `q`: ponto do vidro (m, centro da janela); `inner`: meias-
// dimensões do vão; `r`: raio da câmera no espaço do objeto (r.z < 0 entra na casa).
// Primeiro o raio atravessa o vão da parede (27 cm: o requadro, pintado); depois, a caixa
// do cômodo. A luz cai com a distância da janela, que é por onde ela entra.
vec3 room_behind(vec2 q, vec2 inner, vec3 r, float seed) {
	const float JAMB = 0.27;
	float rz = min(r.z, -1.0e-3);
	float tx = abs(r.x) > 1.0e-4 ? (sign(r.x) * inner.x - q.x) / r.x : 1.0e9;
	float ty = abs(r.y) > 1.0e-4 ? (sign(r.y) * inner.y - q.y) / r.y : 1.0e9;
	float t_exit = min(tx, ty);
	vec3 paint = mix(vec3(0.8, 0.77, 0.7), vec3(0.62, 0.7, 0.7), step(0.7, hash11(seed * 4.1)));
	if (t_exit * -rz < JAMB) {
		return paint * 0.22;
	}
	// quarto: o vão fica fora do centro, a 1,55 m do piso e a 1,25 m do teto
	float off = (hash11(seed * 2.3) - 0.5) * 1.4;
	float rx0 = -1.9 + off;
	float rx1 = 1.9 + off;
	float back = JAMB + 3.6;
	float t_side = abs(r.x) > 1.0e-4 ? ((r.x > 0.0 ? rx1 : rx0) - q.x) / r.x : 1.0e9;
	float t_flat = abs(r.y) > 1.0e-4 ? ((r.y > 0.0 ? 1.25 : -1.55) - q.y) / r.y : 1.0e9;
	float t_back = back / -rz;
	float t = min(t_side, min(t_flat, t_back));
	vec3 p = vec3(q, 0.0) + r * t;
	float depth = -p.z;
	vec3 c;
	if (t == t_flat && r.y < 0.0) {
		// piso de tábuas (ou carpete)
		float plank = hash11(floor(p.x / 0.12) + seed * 9.0);
		c = hash11(seed * 7.7) < 0.5 ? vec3(0.42, 0.28, 0.16) * (0.75 + 0.4 * plank) : vec3(0.45, 0.42, 0.38);
	} else if (t == t_flat) {
		c = vec3(0.85, 0.84, 0.8);
	} else if (t == t_side) {
		c = paint;
		// quadro na parede do lado
		if (abs(p.y - 0.15) < 0.25 && abs(depth - 1.8) < 0.35) {
			c = vec3(0.25, 0.22, 0.2);
		}
	} else {
		c = paint;
		// porta para o resto da casa e um móvel encostado
		float door_x = off + (hash11(seed * 5.3) - 0.5) * 2.4;
		if (abs(p.x - door_x) < 0.45 && p.y < 0.5) {
			c = vec3(0.04, 0.035, 0.03);
		} else if (p.y < -0.75 && abs(p.x - door_x) > 0.7) {
			c = mix(vec3(0.3, 0.22, 0.15), vec3(0.4, 0.4, 0.42), step(0.5, hash11(seed * 1.9)));
		}
	}
	// canto escuro com o piso
	c *= mix(0.6, 1.0, smoothstep(0.0, 0.25, p.y + 1.55));
	float light = 0.1 + 0.3 * exp(-depth * 0.55);
	return c * light;
}

void vertex() {
	BOX_VERTEX
}

void fragment() {
	vec3 n = v_onormal;
	vec3 albedo = trim_color;
	vec3 n_obj = n;
	float rough = 0.6;
	float spec = 0.4;
	if (n.z > 0.5) {
		vec2 q = v_local.xy;
		vec2 hs = v_half.xy;
		if (piece_whole.x > 0.0) {
			q += piece_offset.xy;
			hs = piece_whole.xy;
		}
		float grime = noise_c(vec3(q * 0.4, piece_seed), 2.5);
		albedo = trim_color * (0.86 + 0.2 * grime);
		if (door) {
			float frame = 0.07;
			vec2 leaf_half = hs - vec2(frame, frame * 0.5);
			vec2 lq = q - vec2(0.0, -frame * 0.5);
			float sd_leaf = box_sd(lq, leaf_half);
			if (sd_leaf < 0.0) {
				albedo = leaf_color * (0.85 + 0.25 * grime);
				// 2 colunas × 3 fileiras de almofadas
				vec2 cell = vec2(leaf_half.x, leaf_half.y * 2.0 / 3.0);
				vec2 cq = vec2(abs(lq.x) - cell.x * 0.5, mod(lq.y + leaf_half.y, cell.y) - cell.y * 0.5);
				float sd = box_sd(cq, vec2(cell.x * 0.5 - 0.075, cell.y * 0.5 - 0.085));
				bool glazed = lq.y > leaf_half.y - cell.y;
				if (sd < 0.0) {
					// chanfro: a borda de cima da almofada fica na sombra, a de baixo pega luz
					float bevel = 1.0 - smoothstep(0.0, 0.03, -sd);
					vec2 away = normalize(cq + vec2(1.0e-4));
					n_obj = normalize(n + vec3(-away, 0.0) * bevel * 0.7);
					albedo *= 0.88;
					if (glazed) {
						albedo = vec3(0.035, 0.045, 0.055) * (1.0 - 0.5 * bevel);
						rough = 0.08;
						spec = 0.8;
					}
				}
				// maçaneta
				float knob = length(lq - vec2(leaf_half.x - 0.11, -0.08));
				if (knob < 0.04) {
					albedo = vec3(0.55, 0.5, 0.36);
					rough = 0.3;
					n_obj = normalize(n + vec3((lq - vec2(leaf_half.x - 0.11, -0.08)) * 18.0, 0.0));
				}
				// rebaixo da folha no marco
				albedo *= mix(0.6, 1.0, smoothstep(0.0, 0.03, -sd_leaf));
			}
		} else {
			float frame = 0.085;
			vec2 inner = hs - vec2(frame);
			float sd = box_sd(q, inner);
			if (sd < 0.0) {
				// travessas: uma na horizontal (o encontro das duas folhas) e uma em pé
				float bar = min(abs(q.y) - 0.03, hs.x > 0.5 ? abs(q.x) - 0.018 : 1.0);
				if (bar < 0.0) {
					albedo *= 0.95;
				} else {
					float pick = hash11(piece_seed * 7.3 + 0.2);
					vec3 behind;
					if (detached > 0.5) {
						behind = mix(vec3(0.03, 0.04, 0.05), vec3(0.06, 0.075, 0.09), q.y / hs.y * 0.5 + 0.5);
					} else {
						behind = room_behind(q, inner, BOX_VIEW_RAY, piece_seed);
					}
					if (pick < 0.35) {
						// cortina aberta para os lados, com dobras
						float open = inner.x * (0.6 + 0.12 * sin(q.y * 5.0 + piece_seed * 9.0));
						if (abs(q.x) > open) {
							behind = vec3(0.52, 0.48, 0.4) * (0.6 + 0.4 * sin(q.x * 70.0)) * 0.5;
						}
					} else if (pick < 0.6) {
						// persiana meio descida
						float down = inner.y * (0.1 + 0.9 * hash11(piece_seed * 3.1));
						if (q.y > inner.y - down * 2.0) {
							behind = vec3(0.5, 0.49, 0.45) * (0.45 + 0.3 * step(0.5, fract(q.y / 0.05)));
						}
					}
					// sombra do rebaixo: o vidro fica 5 cm para dentro da moldura
					float recess = smoothstep(0.0, 0.05, min(-sd, bar));
					albedo = behind * mix(0.35, 1.0, recess);
					rough = 0.07;
					spec = 0.85;
					if (glass_broken > 0.5) {
						// cacos em dente junto à moldura e às travessas; o resto é o vão aberto
						float edge = min(-sd, bar);
						float tooth = noise_c(vec3(q * 6.0, piece_seed * 5.0), 3.0);
						float fine = noise_c(vec3(q * 23.0, piece_seed * 9.0), 3.0);
						if (edge > 0.008 + 0.075 * tooth * tooth + 0.025 * fine) {
							// o vão aberto: o cômodo sem vidro na frente (ou o escuro do painel solto)
							albedo = detached > 0.5 ? behind * 0.22 : room_behind(q, inner, BOX_VIEW_RAY, piece_seed) * 1.15;
							rough = 0.95;
							spec = 0.05;
						} else {
							// o caco que ficou: mais claro na aresta quebrada
							albedo = mix(albedo, vec3(0.55, 0.62, 0.64), 0.25);
						}
					}
				}
			} else {
				// chanfro da moldura para dentro
				float bevel = 1.0 - smoothstep(0.0, 0.02, sd);
				vec2 away = normalize(q / hs + vec2(1.0e-4));
				n_obj = normalize(n + vec3(-away, 0.0) * bevel * 0.6);
			}
		}
	}
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(n_obj);
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = mix(1.0, v_vol.y, 0.6);
}

void light() {
	BOX_LIGHT
}
