// Parede de madeira com tábuas de revestimento sobrepostas ("clapboard"): ripas
// horizontais com sombra na junta, emendas de topo, rodapé e sujeira. A face de dentro
// do painel é gesso pintado e os cantos são madeira crua: dá para ler o painel que voa.
//
// mode 0: painel de parede (só a face +z é revestida) · mode 1: todas as faces laterais
// (galpão). `vertical` troca as ripas por tábuas em pé com mata-junta.
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.8, 0.8, 0.76);
uniform vec3 trim_color : source_color = vec3(0.9, 0.9, 0.86);
uniform float lap = 0.15;      // largura exposta da ripa (m): 6 polegadas
uniform float skirt = 0.24;    // altura do rodapé (m); 0 = sem rodapé
uniform int mode = 0;
uniform bool vertical = false;

void vertex() {
	BOX_VERTEX
}

void fragment() {
	vec3 n = v_onormal;
	vec3 an = abs(n);
	vec3 albedo;
	vec3 n_obj = n;
	bool sided = (mode == 1) ? (an.y < 0.5) : (n.z > 0.5);
	if (sided) {
		float u = (an.z > 0.5 ? v_local.x : v_local.z) + piece_offset.x;
		float h = v_local.y + v_half.y;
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
		// respingo de terra junto ao chão
		albedo = mix(albedo, albedo * vec3(0.72, 0.66, 0.56), (1.0 - smoothstep(0.0, 0.8, h)) * 0.4);
		if (!vertical && h < skirt) {
			albedo = trim_color * (0.8 + 0.25 * grime) * mix(1.0, 0.55, smoothstep(skirt - 0.035, skirt, h));
		} else {
			// a ripa é inclinada: a face olha um pouco para cima e a borda de baixo, para baixo
			vec3 axis = vertical ? (an.z > 0.5 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0)) : vec3(0.0, 1.0, 0.0);
			n_obj = normalize(n + axis * (0.1 - lip * 0.9 + joint * 0.35) * aa);
		}
	} else if (mode == 0 && n.z < -0.5) {
		// lado de dentro: gesso pintado, com as juntas das placas (1,2 m)
		float seam = 1.0 - smoothstep(0.004, 0.012, abs(fract(v_local.x / 1.2 + piece_seed) - 0.5));
		float mott = noise_c(vec3(v_local.xy * 0.21, piece_seed), 2.5);
		albedo = vec3(0.74, 0.72, 0.65) * (0.9 + 0.16 * mott) * mix(1.0, 0.82, seam);
	} else {
		float along_e = an.x > 0.5 ? v_local.y : v_local.x;
		float across_e = an.x > 0.5 ? v_local.z : (an.y > 0.5 ? v_local.z : v_local.y);
		albedo = raw_wood(along_e, across_e, piece_seed);
	}
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(n_obj);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	AO = mix(1.0, v_vol.y, 0.6);
}

void light() {
	BOX_LIGHT
}
