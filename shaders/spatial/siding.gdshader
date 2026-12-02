// Parede de casa de madeira em camadas, desenhada numa caixa só (a peça da física):
//   fora:   tábuas de revestimento sobrepostas ("clapboard") com sombra na junta,
//           emendas de topo, rodapé, sujeira, chuva e oclusão junto ao chão e ao beiral;
//   dentro: gesso pintado com rodapé, tomadas, quadros e a janela ou a porta do painel
//           (`inner_side` 0), ou a estrutura aberta do sótão, montantes sobre o OSB
//           desenhados com profundidade (`inner_side` 1, empena);
//   bordas: a seção da parede (revestimento, OSB, montante 2×6 a cada 40,6 cm com lã de
//           vidro entre eles, gesso). É o que se lê no painel que voa e nas tábuas da quebra.
//
// mode 0: painel de parede (a face +z é a de fora) · mode 1: galpão ou trailer (todas as
// faces laterais são de fora; depois da quebra, a placa sabe o lado de fora pelo sinal de
// `piece_offset`) · mode 2: parede interna (gesso dos dois lados, vão vazio).
// `vertical` troca as ripas por tábuas em pé com mata-junta; `metal`, por chapa trapezoidal.
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"
#include "inc/frame_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.8, 0.8, 0.76);
uniform vec3 trim_color : source_color = vec3(0.9, 0.9, 0.86);
uniform vec3 interior_color : source_color = vec3(0.82, 0.8, 0.74);
uniform vec3 accent_color : source_color = vec3(0.72, 0.76, 0.74);
uniform float lap = 0.15;      // largura exposta da ripa (m): 6 polegadas
uniform float skirt = 0.24;    // altura do rodapé (m); 0 = sem rodapé
uniform int mode = 0;
uniform int inner_side = 0;
uniform float thick = 0.2;     // espessura da parede (m): a malha da empena não diz
uniform bool vertical = false;
uniform bool metal = false;
uniform bool contact_ao = true;
// verso das placas do galpão desmontado: 0 montantes · 1 lambri (trailer)
uniform int inner_look = 0;
// janela ou porta do painel em coordenadas da parede (centro u, centro h, meia-largura,
// meia-altura; meia-altura negativa = porta), para o lado de dentro. Zero = sem vão.
instance uniform vec4 wall_opening = vec4(0.0);

void vertex() {
	BOX_VERTEX
}

void fragment() {
	vec3 n = v_onormal;
	vec3 an = abs(n);
	vec3 albedo;
	vec3 n_obj = n;
	float rough = 0.85;
	float spec = 0.3;
	float metal_k = 0.0;
	float ao = 1.0;
	float wall_h = v_half.y * 2.0;
	float h = v_local.y + v_half.y;

	// 0 = lado de fora · 1 = lado de dentro · 2 = borda
	int face = 2;
	// placa do galpão desmontado: eixo da espessura e sinal do lado de fora
	int ax = -1;
	float out_s = 1.0;
	if (mode == 0) {
		face = n.z > 0.5 ? 0 : (n.z < -0.5 ? 1 : 2);
	} else if (mode == 2) {
		face = an.z > 0.5 ? 1 : 2;
	} else {
		float thin = min(v_half.x, min(v_half.y, v_half.z));
		if (thin < 0.05) {
			ax = v_half.x == thin ? 0 : (v_half.y == thin ? 1 : 2);
			out_s = piece_offset[ax] < 0.0 ? -1.0 : 1.0;
			face = an[ax] > 0.5 ? (n[ax] * out_s > 0.0 ? 0 : 1) : 2;
		} else {
			face = an.y < 0.5 ? 0 : 2;
		}
	}
	// coordenada ao longo da parede (m): continua de um painel para o outro
	float u = (an.z > 0.5 || an.y > 0.5 ? v_local.x + piece_offset.x : v_local.z + piece_offset.z);
	vec3 u_axis = an.z > 0.5 || an.y > 0.5 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);

	if (face == 0 && ax == 1) {
		// cobertura da placa de cima do galpão: manta asfáltica em faixas
		float row = (v_local.z + piece_offset.z + 30.0) / 0.9;
		float lip = 1.0 - smoothstep(0.0, 0.03, fract(row));
		albedo = vec3(0.17, 0.17, 0.18) * (0.85 + 0.3 * texture(wind_noise, vec3(v_local.xz * 2.1, piece_seed)).a) * mix(1.0, 0.6, lip);
		rough = mix(0.9, 0.35, rain_wet);
		albedo *= 1.0 - 0.35 * rain_wet;
	} else if (face == 0) {
		float across_h = h;
		float along_u = u;
		if (metal) {
			// chapa trapezoidal galvanizada: nervura grande a cada 30,5 cm, duas pequenas entre elas
			float x = (fract(u / 0.305 + 0.5) - 0.5) * 0.305;
			float big = smoothstep(0.012, 0.016, abs(x)) * (1.0 - smoothstep(0.036, 0.04, abs(x)));
			float small = 1.0 - smoothstep(0.004, 0.008, abs(abs(x) - 0.1));
			float aa = clamp(1.3 - fwidth(u / 0.305) * 3.0, 0.0, 1.0);
			n_obj = normalize(n + u_axis * sign(x) * big * 0.9 * aa + u_axis * small * 0.3 * aa);
			float streak = noise_c(vec3(u * 0.6 + piece_seed, h * 0.05, piece_seed * 0.3), 3.0);
			float rust = smoothstep(0.55, 0.85, noise_c(vec3(u * 0.25, h * 0.3, piece_seed + 0.4), 3.0)) * (1.0 - smoothstep(0.0, 0.9, h) * 0.6);
			albedo = base_color * (0.8 + 0.3 * streak);
			albedo = mix(albedo, vec3(0.42, 0.22, 0.1), rust * 0.7);
			// fileira de parafusos nas terças
			float screw = (1.0 - smoothstep(0.004, 0.007, length(vec2(abs(x) - 0.06, (fract(h / 0.9) - 0.5) * 0.9))));
			albedo = mix(albedo, vec3(0.2), screw * aa);
			metal_k = 0.35 * (1.0 - rust);
			rough = 0.45 + 0.4 * rust;
			spec = 0.5;
		} else {
			float along = vertical ? h : u;
			float across = vertical ? u + 50.0 : h;
			float row = across / lap;
			float id = floor(row);
			float f = fract(row);
			// longe, a ripa fica menor que o pixel: o padrão some em vez de serrilhar
			float aa = clamp(1.3 - fwidth(row) * 1.6, 0.0, 1.0);
			float tone = hash11(id + piece_seed * 17.0);
			float joint = smoothstep(0.78, 0.97, f);
			float lip = 1.0 - smoothstep(0.0, 0.08, f);
			float butt_at = fract((along + hash11(id * 3.1 + piece_seed * 5.0) * 3.7) / 3.7);
			float butt = 1.0 - smoothstep(0.0015, 0.004, abs(butt_at - 0.5));
			float grime = noise_c(vec3(u * 0.11 + piece_seed, h * 0.05, piece_seed * 0.37), 3.0);
			float grain = texture(wind_noise, vec3(along * 0.9, across * 5.0, piece_seed)).a;

			albedo = base_color * (0.92 + 0.14 * tone * aa);
			albedo *= mix(1.0, 0.5, joint * aa) * mix(1.0, 0.72, butt * aa);
			albedo *= (0.86 + 0.28 * grime) * (0.94 + 0.12 * grain);
			if (!vertical && h < skirt) {
				albedo = trim_color * (0.8 + 0.25 * grime) * mix(1.0, 0.55, smoothstep(skirt - 0.035, skirt, h));
			} else {
				// a ripa é inclinada: a face olha um pouco para cima e a borda de baixo, para baixo
				vec3 axis = vertical ? u_axis : vec3(0.0, 1.0, 0.0);
				n_obj = normalize(n + axis * (0.1 - lip * 0.9 + joint * 0.35) * aa);
			}
		}
		// respingo de terra junto ao chão
		albedo = mix(albedo, albedo * vec3(0.72, 0.66, 0.56), (1.0 - smoothstep(0.0, 0.8, h)) * 0.4);
		// chuva: a tinta escurece e ganha brilho; debaixo do beiral molha menos
		float wet = rain_wet * (contact_ao ? mix(1.0, 0.45, smoothstep(wall_h * 0.6, wall_h, h)) : 1.0);
		albedo *= 1.0 - 0.25 * wet;
		rough = mix(rough, 0.35, wet);
		if (contact_ao && ax < 0) {
			// oclusão de contato: junto ao chão e debaixo do beiral
			ao *= mix(0.5, 1.0, smoothstep(0.0, 0.4, h));
			if (mode == 0) {
				ao *= mix(0.55, 1.0, smoothstep(0.0, 0.6, wall_h - h));
			}
		}
	} else if (face == 1) {
		if (mode == 1) {
			// verso das placas do galpão ou do trailer
			if (inner_look == 1) {
				// lambri de madeira escura com frisos
				float groove = 1.0 - smoothstep(0.003, 0.006, abs(fract(u / 0.203 + hash11(floor(u / 0.406)) * 0.3) - 0.5) * 0.203 - 0.098);
				albedo = vec3(0.32, 0.2, 0.11) * (0.8 + 0.4 * texture(wind_noise, vec3(u * 0.4, h * 0.05, piece_seed)).a) * (1.0 - 0.6 * groove);
				rough = 0.55;
			} else {
				vec3 r = BOX_VIEW_RAY;
				vec3 nf = -n;          // para dentro da placa
				float rn = max(dot(r, nf), 1.0e-3);
				vec3 v_axis = ax == 1 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
				vec3 ua = ax == 0 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
				float u0 = dot(v_local, ua) + dot(piece_offset, ua);
				float slope = dot(r, ua) / rn;
				float depth = v_half[ax] * 2.0 - 0.012;
				float gap = ax == 1 ? RAFTER_GAP : 0.61;
				vec3 hit = frame_hit(u0, slope, depth, gap, 0.038);
				albedo = frame_look(hit, dot(v_local, v_axis), dot(r, v_axis) / rn, depth, gap, 0.038, metal ? 1 : 2, piece_seed,
					n, ua, slope, n_obj, ao);
			}
		} else if (inner_side == 1) {
			// sótão: montantes da empena sobre o verso do OSB, com profundidade
			vec3 r = BOX_VIEW_RAY;
			float rn = max(r.z, 1.0e-3);
			float depth = thick - SIDING_T - OSB_T;
			float slope = r.x / rn;
			vec3 hit = frame_hit(u, slope, depth, STUD_GAP, STUD_W);
			albedo = frame_look(hit, v_local.y, r.y / rn, depth, STUD_GAP, STUD_W, 0, piece_seed, n, vec3(1.0, 0.0, 0.0), slope, n_obj, ao);
		} else {
			// gesso pintado: um tom por casa, às vezes uma parede de outra cor
			vec3 paint = hash11(piece_seed * 3.7 + 0.1) < 0.3 ? accent_color : interior_color;
			vec4 opening = mode == 0 ? wall_opening : vec4(0.0);
			// o lado de dentro olha para -z: o u da parede corre ao contrário
			albedo = interior_finish(u, h, wall_h, paint, piece_seed + (n.z < 0.0 ? 0.0 : 0.5), opening, n, u_axis, n_obj, rough, spec, ao);
		}
	} else {
		if (mode == 1) {
			// borda da placa: chapa ou tábua por fora, montante ou terça por dentro
			float d = ax >= 0 ? (v_half[ax] - v_local[ax] * out_s) : 1.0;
			albedo = d < 0.012 ? base_color * 0.7 : lumber(an.y > 0.5 ? u : h, d, piece_seed);
		} else {
			float d = thick * 0.5 - v_local.z;
			bool plate = an.y > 0.5;
			// o corte da ponta (face ±x) cai ou não num montante conforme a posição na parede
			albedo = wall_section(d, thick, mode == 2 ? 2 : inner_side, plate, v_local.x + piece_offset.x, h, wall_h, base_color, piece_seed, ao);
		}
		rough = 0.85;
	}
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(n_obj);
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal_k;
	AO = mix(1.0, v_vol.y, 0.6) * ao;
}

void light() {
	BOX_LIGHT
}
