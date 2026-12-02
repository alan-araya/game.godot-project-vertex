// Laje de fundação da casa e o que fica em cima dela. Com a casa de pé quase nada disso
// aparece; com a casa varrida (EF4-EF5) é o que sobra no lote:
//   borda de concreto (15 cm) · soleira de madeira tratada (verde) sob as paredes de
//   fora, com os chumbadores a cada 1,22 m e os pregos arrancados dos montantes ·
//   soleira comum sob a parede interna e marcas das divisórias (só desenho) ·
//   piso de cada cômodo (carpete, tábua, vinil, cerâmica) · flange do vaso e ralo no
//   banheiro.
// `slab_rooms` (uniform de instância, m no espaço da laje): x da parede interna, z da
// divisória do lado maior, z da divisória do lado menor, x da parede do banheiro.
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"
#include "inc/frame_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.5, 0.5, 0.48);
instance uniform vec4 slab_rooms = vec4(0.0, 0.0, 0.0, 0.0);

void vertex() {
	BOX_VERTEX
}

// concreto moldado, em coordenadas do mundo (a laje nunca sai do lugar)
vec3 concrete(vec3 w, float side) {
	float mott = noise_c(w * 0.09, 3.0);
	float fine = texture(wind_noise, w * 0.9).a;
	float grit = texture(wind_noise, w.zxy * 3.7 + 0.3).a;
	vec3 c = base_color * (0.78 + 0.34 * mott) * (0.9 + 0.2 * fine) * (0.88 + 0.24 * grit);
	float damp = (1.0 - smoothstep(0.0, 0.22, w.y)) * side;
	return mix(c, c * vec3(0.55, 0.56, 0.48), damp * (0.4 + 0.6 * mott));
}

void fragment() {
	vec3 n = v_onormal;
	vec3 an = abs(n);
	vec3 n_obj = n;
	vec3 albedo;
	float rough = 0.93;
	float spec = 0.25;
	float ao = 1.0;
	if (n.y > 0.5) {
		vec2 p = v_local.xz;
		vec2 hs = v_half.xz;
		float ex = hs.x - abs(p.x);
		float ez = hs.y - abs(p.y);
		float e = min(ex, ez);
		float seed = piece_seed;
		if (e < 0.15) {
			albedo = concrete(v_world, 0.0);
		} else if (e < 0.35) {
			// soleira de madeira tratada sob a parede de fora (o verde do CCA), presa por
			// chumbadores; os montantes foram arrancados e deixaram os pregos
			float along = ex < ez ? p.y : p.x;
			albedo = lumber(along, e, seed + 0.5) * vec3(0.78, 0.92, 0.7);
			vec2 bolt = vec2((fract(along / 1.22 + 0.5) - 0.5) * 1.22, e - 0.25);
			float rb = length(bolt);
			if (rb < 0.038) {
				albedo = rb < 0.022 ? (rb < 0.009 ? vec3(0.55, 0.53, 0.5) : vec3(0.22, 0.22, 0.23)) : vec3(0.42, 0.42, 0.43);
				rough = 0.5;
				spec = 0.5;
				n_obj = normalize(n + vec3(bolt.x, 0.0, bolt.y) * 12.0 * step(0.022, rb));
			}
			float nail = length(vec2((fract(along / STUD_GAP + 0.5) - 0.5) * STUD_GAP, abs(e - 0.25) - 0.04));
			albedo *= mix(0.35, 1.0, smoothstep(0.003, 0.006, nail));
			// quina da soleira (3,8 cm de altura): as duas bordas mais escuras
			float lip = min(e - 0.15, 0.35 - e);
			albedo *= mix(0.55, 1.0, smoothstep(0.0, 0.012, lip));
		} else {
			float inner_x = slab_rooms.x;
			// soleira da parede interna e marcas das divisórias (só desenho)
			bool left = p.x < inner_x;
			float split_z = left ? slab_rooms.y : slab_rooms.z;
			float d_inner = abs(p.x - inner_x) - 0.06;
			float d_part = abs(p.y - split_z) - 0.045;
			bool bath_side = !left && p.y < slab_rooms.z;
			float d_bath = bath_side ? abs(p.x - slab_rooms.w) - 0.045 : 1.0;
			float d_plate = min(d_inner, min(d_part, d_bath));
			// cômodo: 0 sala · 1 cozinha · 2 quarto · 3 banheiro · 4 outro quarto
			float room = left ? (p.y > split_z ? 0.0 : 1.0) : (p.y > split_z ? 2.0 : (p.x > slab_rooms.w ? 3.0 : 4.0));
			float rh = hash11(room * 3.3 + seed * 11.0);
			if (d_plate < 0.0) {
				albedo = lumber(d_inner < 0.0 ? p.y : (d_part < 0.0 ? p.x : p.y), d_plate, seed + 0.8);
				float nail = (fract((d_inner < 0.0 ? p.y : p.x) / STUD_GAP + 0.5) - 0.5) * STUD_GAP;
				albedo *= mix(0.4, 1.0, smoothstep(0.003, 0.006, length(vec2(nail, d_plate + 0.03))));
				albedo *= mix(0.6, 1.0, smoothstep(0.0, 0.01, -d_plate));
			} else if (room == 3.0 || (room == 1.0 && rh < 0.7)) {
				if (room == 3.0) {
					// cerâmica branca de 20 cm com rejunte
					vec2 t = fract(p / 0.2);
					float grout = 1.0 - smoothstep(0.02, 0.05, min(min(t.x, 1.0 - t.x), min(t.y, 1.0 - t.y)));
					albedo = vec3(0.8, 0.8, 0.77) * (0.92 + 0.1 * hash21(floor(p / 0.2) + seed)) * mix(1.0, 0.55, grout);
					rough = mix(0.25, 0.8, grout);
					spec = 0.5;
					// flange do vaso junto à parede do fundo e ralo do box
					vec2 flange = vec2((slab_rooms.w + hs.x - 0.35) * 0.5, -hs.y + 0.35 + 0.32);
					float rf = length(p - flange);
					if (rf < 0.1) {
						albedo = rf < 0.052 ? vec3(0.02) : vec3(0.84, 0.84, 0.8);
						rough = 0.4;
					}
					vec2 drain = vec2(slab_rooms.w + 0.5, slab_rooms.z - 0.5);
					if (rect_sd(p - drain, vec2(0.05)) < 0.0) {
						albedo = vec3(0.4) * (0.6 + 0.4 * step(0.5, fract((p.x - drain.x) / 0.01)));
						rough = 0.4;
					}
				} else {
					// vinil em quadrados de 30 cm, dois tons alternados
					vec2 cell = floor(p / 0.3);
					float alt = mod(cell.x + cell.y, 2.0);
					albedo = mix(vec3(0.75, 0.72, 0.64), vec3(0.45, 0.34, 0.24), alt * step(0.4, rh));
					albedo *= 0.92 + 0.1 * texture(wind_noise, vec3(p * 0.7, seed)).a;
					vec2 t = fract(p / 0.3);
					albedo *= mix(1.0, 0.75, 1.0 - smoothstep(0.004, 0.012, min(min(t.x, 1.0 - t.x), min(t.y, 1.0 - t.y))));
					rough = 0.45;
					spec = 0.45;
				}
			} else if ((room == 0.0 || room == 1.0) && rh < 0.85) {
				// tábua corrida de 12 cm ao longo de x, emendas de topo desencontradas
				float row = p.y / 0.12;
				float id = floor(row);
				float joint_at = fract((p.x + hash11(id + seed) * 3.0) / 1.8);
				float tone = hash11(id * 1.7 + floor((p.x + hash11(id + seed) * 3.0) / 1.8) + seed);
				albedo = lumber(p.x, p.y, seed + tone) * vec3(0.95, 0.78, 0.6) * (0.75 + 0.35 * tone);
				albedo *= mix(1.0, 0.5, 1.0 - smoothstep(0.0, 0.04, min(fract(row), 1.0 - fract(row))));
				albedo *= mix(1.0, 0.6, 1.0 - smoothstep(0.0, 0.003, min(joint_at, 1.0 - joint_at) * 1.8));
				rough = 0.45;
				spec = 0.45;
			} else {
				// carpete: cor por cômodo, fibra e marcas de uso
				vec3 tint = mix(vec3(0.6, 0.55, 0.46), vec3(0.45, 0.5, 0.55), hash11(room + seed * 5.0));
				tint = mix(tint, vec3(0.5, 0.52, 0.42), step(0.75, rh));
				float fiber = texture(wind_noise, vec3(p * 6.0, seed + room * 0.1)).a;
				float wear = noise_c(vec3(p * 0.35, seed + 0.3), 2.5);
				albedo = tint * (0.8 + 0.3 * fiber) * (0.9 + 0.15 * wear);
				rough = 1.0;
				spec = 0.15;
			}
			// sombra de contato junto às soleiras (as paredes que estavam ali)
			ao *= mix(0.75, 1.0, smoothstep(0.0, 0.12, min(e - 0.35, max(d_plate, 0.0) + step(d_plate, 0.0))));
		}
		// chuva sobre o que ficou exposto
		albedo *= 1.0 - 0.25 * rain_wet;
		rough = mix(rough, 0.3, rain_wet * 0.7);
	} else {
		albedo = concrete(v_world, 1.0 - an.y);
	}
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(n_obj);
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = mix(1.0, v_vol.y, 0.6) * ao;
}

void light() {
	BOX_LIGHT
}
