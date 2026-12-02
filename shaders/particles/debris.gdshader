// Detritos leves na GPU: terra, folhas, lascas, telhas. Cada partícula é carregada
// pelo campo de velocidade da simulação com o arrasto de um corpo pequeno:
//     dv/dt = (vento - v) / tau - g        tau = w_t / g
// onde w_t é a velocidade terminal de queda (1,5 a 12 m/s: de folha a lasca de madeira).
// É a equação do detrito compacto de Tachikawa/Holmes linearizada no tempo de resposta.
//
// O sistema emite tudo de uma vez e nunca reinicia: a vida de cada partícula é
// controlada aqui (CUSTOM.x vida restante · CUSTOM.y vida total · CUSTOM.z tamanho ·
// CUSTOM.w fase do giro).
//   BURST = 0: poeira contínua, nasce no chão onde o vento passa do limiar
//   BURST = 1: lascas, nascem nos eventos enviados pela CPU (peça que se soltou)
//
// Forma (desde dez/2026): cada partícula é uma célula do atlas de detritos
// (assets/textures/debris_atlas.png, tools/gen_debris_atlas.py). O evento manda a categoria
// no alpha da cor (DebrisSprites.code: (cat + 0,5) / 16); aqui ela vira uma das 8 células de
// POOL daquela categoria, por sorteio fixo, gravada no alpha da cor da partícula
// (DebrisSprites.cell_code: (célula + 0,5) / 64, + 0,5 se cai como folha). CELL_SHAPE dá a
// proporção e o comprimento (m) do retângulo. As tabelas são espelho de
// scripts/fx/debris_sprites.gd (o teste confere).
//
// Pousada: no chão (parada ou escorregando) a partícula deita (assenta em ~0,1 s numa orientação plana com um
// rumo e uma inclinação de até 3° sorteados, de frente ou de costas) e a vida corre devagar
// (REST_BURN), para o chão depois da passagem ficar coberto. Evento novo pode reaproveitar
// partícula pousada; poeira pousada só dá lugar a uma nova devagar. O desenho a encosta no chão
// (debris_draw.gdshader). A física do voo não mudou.
shader_type particles;
render_mode disable_velocity, disable_force, keep_data;

uniform sampler3D vel_tex : filter_linear, repeat_disable;
uniform vec3 box_min = vec3(-128.0, 0.0, -128.0);
uniform vec3 box_size = vec3(256.0, 128.0, 256.0);

uniform float sim_dt = 0.0;
uniform uint frame_seed = 0u;
uniform int burst = 0;
uniform int amount = 1000;

// poeira contínua
uniform vec3 storm_center = vec3(0.0);
uniform float spawn_radius = 100.0;
uniform float lift_wind = 14.0;
uniform float whole_box = 0.0;
// fração das partículas que podem nascer (governador de qualidade)
uniform float active_fraction = 1.0;

// eventos (até 8 por frame)
uniform int event_count = 0;
uniform vec4 event_pos[8];     // xyz · w = raio
uniform vec4 event_vel[8];     // xyz
uniform vec4 event_color[8];   // rgb (tinge) · a = categoria (DebrisSprites.code)
uniform ivec2 event_range[8];  // primeiro índice, quantidade

// vida gasta por segundo pousado (1 = como no ar). Estimativa de aparência: os detritos
// dos eventos ficam ~10× mais; da poeira, só uma parte (DUST_KEEP) fica, ~12× mais.
const float REST_BURN_BURST = 0.1;
const float REST_BURN_DUST = 0.08;
const float DUST_KEEP = 0.6;
// tentativas por segundo de a poeira pousada dar lugar a uma nova (a morta tenta 1,5/s)
const float DUST_RECLAIM = 0.08;
// altura do centro da partícula parada no chão (o voo prende em 0,04 m)
const float GROUND_Y = 0.06;

// ---- espelho de DebrisSprites (scripts/fx/debris_sprites.gd) ----
const int CAT_LEAF = 0;
const int CAT_NEEDLE = 1;
const int CAT_GROUND = 9;
// proporção (largura / comprimento), comprimento mínimo e máximo (m)
const vec4 CELL_SHAPE[32] = vec4[](
	vec4(0.62, 0.07, 0.12, 0.0), vec4(0.60, 0.07, 0.12, 0.0), vec4(0.58, 0.06, 0.11, 0.0), vec4(0.36, 0.07, 0.12, 0.0),
	vec4(0.62, 0.07, 0.12, 0.0), vec4(0.58, 0.06, 0.11, 0.0), vec4(0.50, 0.05, 0.10, 0.0), vec4(0.55, 0.12, 0.25, 0.0),
	vec4(0.16, 0.20, 0.60, 0.0), vec4(0.26, 0.30, 0.60, 0.0), vec4(0.50, 0.12, 0.30, 0.0), vec4(0.14, 0.10, 0.35, 0.0),
	vec4(0.32, 0.15, 0.40, 0.0), vec4(0.50, 0.15, 0.35, 0.0), vec4(0.60, 0.05, 0.15, 0.0), vec4(0.28, 0.25, 0.60, 0.0),
	vec4(0.70, 0.20, 0.33, 0.0), vec4(0.45, 0.25, 0.35, 0.0), vec4(0.85, 0.15, 0.28, 0.0), vec4(0.40, 0.20, 0.50, 0.0),
	vec4(0.75, 0.15, 0.40, 0.0), vec4(0.80, 0.10, 0.40, 0.0), vec4(0.80, 0.10, 0.30, 0.0), vec4(0.70, 0.15, 0.40, 0.0),
	vec4(0.50, 0.05, 0.15, 0.0), vec4(0.80, 0.04, 0.12, 0.0), vec4(0.90, 0.06, 0.16, 0.0), vec4(0.85, 0.08, 0.20, 0.0),
	vec4(0.30, 0.15, 0.40, 0.0), vec4(0.50, 0.12, 0.30, 0.0), vec4(1.00, 0.08, 0.18, 0.0), vec4(0.80, 0.06, 0.16, 0.0));
// 8 células por categoria
const int POOL[96] = int[](
	0, 1, 2, 3, 0, 2, 4, 5,
	7, 7, 7, 7, 7, 7, 12, 14,
	8, 9, 10, 11, 8, 9, 11, 14,
	12, 13, 12, 13, 14, 14, 11, 8,
	16, 17, 18, 16, 17, 18, 10, 9,
	19, 20, 19, 20, 15, 21, 22, 11,
	22, 21, 20, 22, 23, 10, 15, 8,
	15, 15, 19, 20, 9, 8, 11, 15,
	24, 25, 24, 25, 24, 25, 24, 25,
	26, 27, 30, 28, 29, 0, 4, 6,
	31, 31, 30, 26, 31, 27, 31, 30,
	23, 22, 31, 10, 24, 23, 20, 11);

uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float rnd(uint index, uint k) {
	return float(pcg(index * 31u + k + frame_seed)) / 4294967295.0;
}

float stable(uint index, uint k) {
	return float(pcg(index * 131u + k)) / 4294967295.0;
}

vec3 wind_at(vec3 p) {
	vec3 uvw = (p - box_min) / box_size;
	if (any(lessThan(uvw, vec3(0.0))) || any(greaterThan(uvw, vec3(1.0)))) {
		return vec3(0.0);
	}
	return textureLod(vel_tex, uvw, 0.0).xyz;
}

// categoria -> alpha da partícula (célula sorteada + se cai como folha)
float pick_cell(int cat, float r, bool leafy) {
	int c = clamp(cat, 0, 11);
	int cell = POOL[c * 8 + clamp(int(r * 8.0), 0, 7)];
	return (float(cell) + 0.5) / 64.0 + (leafy ? 0.5 : 0.0);
}

void start() {
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = vec3(0.0, -100.0, 0.0);
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(0.0, 1.0, stable(INDEX, 7u), stable(INDEX, 9u) * 6.28);
	COLOR = vec4(0.4, 0.33, 0.25, (26.5) / 64.0);
}

void process() {
	float dt = sim_dt;
	vec3 pos = TRANSFORM[3].xyz;
	vec3 vel = VELOCITY;
	float size_rnd = stable(INDEX, 7u);
	// no chão no frame anterior (parada ou escorregando com o vento rasteiro)
	bool was_resting = CUSTOM.x > 0.0 && pos.y < GROUND_Y && vel.y < 1.0;
	bool keeper = burst == 1 || stable(INDEX, 27u) < DUST_KEEP;
	float burn = was_resting && keeper ? (burst == 1 ? REST_BURN_BURST : REST_BURN_DUST) : 1.0;
	float life = CUSTOM.x - dt * burn;
	float total = CUSTOM.y;
	bool spawned = false;

	if (dt > 0.0 && (life <= 0.0 || was_resting)) {
		bool dead = life <= 0.0;
		if (burst == 1) {
			for (int e = 0; e < event_count; e++) {
				int rel = (int(INDEX) - event_range[e].x + amount) % amount;
				if (rel < event_range[e].y) {
					vec3 jitter = vec3(rnd(INDEX, 1u), rnd(INDEX, 2u), rnd(INDEX, 3u)) - 0.5;
					pos = event_pos[e].xyz + jitter * 2.0 * event_pos[e].w;
					pos.y = max(pos.y, 0.1);
					vel = event_vel[e].xyz * (0.4 + rnd(INDEX, 4u)) + jitter * 6.0;
					total = 4.0 + rnd(INDEX, 5u) * 8.0;
					life = total;
					COLOR.rgb = event_color[e].rgb * (0.7 + 0.5 * rnd(INDEX, 6u));
					int cat = int(event_color[e].a * 16.0);
					// folha (larga ou agulha): leve, cai devagar (ver tau abaixo)
					COLOR.a = pick_cell(cat, rnd(INDEX, 30u), cat == CAT_LEAF || cat == CAT_NEEDLE);
					spawned = true;
				}
			}
		} else if (stable(INDEX, 21u) < active_fraction && rnd(INDEX, 11u) < dt * (dead ? 1.5 : DUST_RECLAIM)) {
			// tenta nascer num ponto do chão; só nasce se o vento ali levanta poeira
			vec3 at;
			if (whole_box > 0.5) {
				at = box_min + vec3(rnd(INDEX, 12u), 0.0, rnd(INDEX, 13u)) * box_size;
			} else {
				float a = rnd(INDEX, 12u) * 6.2831853;
				float r = sqrt(rnd(INDEX, 13u)) * spawn_radius;
				at = storm_center + vec3(cos(a), 0.0, sin(a)) * r;
			}
			at.y = 0.15 + rnd(INDEX, 14u) * 1.2;
			vec3 w = wind_at(at);
			float need = lift_wind * (0.7 + 0.9 * rnd(INDEX, 15u)) * (0.6 + size_rnd);
			if (length(w.xz) > need) {
				pos = at;
				vel = w * 0.3;
				total = 3.0 + rnd(INDEX, 16u) * 9.0;
				life = total;
				// terra, cascalho, palha, capim e folhas: as células da terra têm cor própria; a
				// folha verde é tingida por esta cor
				float tone = rnd(INDEX, 17u);
				COLOR.rgb = mix(vec3(0.12, 0.2, 0.06), vec3(0.35, 0.33, 0.12), tone);
				COLOR.a = pick_cell(CAT_GROUND, rnd(INDEX, 18u), false);
				spawned = true;
			}
		}
		if (!spawned && dead) {
			life = 0.0;
			pos = vec3(0.0, -100.0, 0.0);
			vel = vec3(0.0);
		}
	}

	// decodifica a célula
	float code = COLOR.a * 2.0;
	bool leafy = code >= 1.0;
	int cell = clamp(int(fract(code) * 32.0), 0, 31);
	vec4 shape = CELL_SHAPE[cell];

	// tempo de resposta: partículas grandes são mais pesadas e seguem menos o vento
	float tau = mix(0.15, 1.2, size_rnd * size_rnd);
	// folha: leve, cai a 1,2 a 2 m/s no ar parado (tau = w_t / g)
	if (leafy) {
		tau = mix(0.12, 0.2, size_rnd);
	}

	if (life > 0.0) {
		vec3 w = wind_at(pos);
		vec3 acc = (w - vel) / tau + vec3(0.0, -9.81, 0.0);
		vel += acc * dt;
		pos += vel * dt;
		if (pos.y < 0.04) {
			pos.y = 0.04;
			vel.y = abs(vel.y) * 0.25;
			vel.xz *= 0.6;
			// parou no chão com vento fraco: fica ali até o fim da vida
			if (length(w) < 5.0) {
				vel = vec3(0.0);
			}
		}
		// fora da caixa não há campo de vento: a partícula some em meio segundo, em vez de
		// parar no ar e desenhar o contorno da caixa
		if (any(lessThan(pos.xz, box_min.xz)) || any(greaterThan(pos.xz, box_min.xz + box_size.xz)) || pos.y > box_min.y + box_size.y) {
			life = min(life, 0.5);
		}
	}

	// orientação: gira em torno de um eixo próprio, mais rápido quanto mais rápido voa
	bool on_ground = life > 0.0 && pos.y < GROUND_Y && vel.y < 1.0;
	bool resting = on_ground && dot(vel, vel) < 1.0e-4;
	float spin = CUSTOM.w + (resting ? 0.0 : dt * (1.0 + length(vel) * 0.6) * (0.5 + size_rnd));
	vec3 bx;
	vec3 by;
	if (on_ground) {
		// deitada: a face do retângulo para cima (ou para baixo: mostra o verso), rumo sorteado
		// que gira devagar enquanto ela escorrega, inclinação pequena
		float yaw = stable(INDEX, 24u) * 6.2831853 + spin * 0.25;
		vec3 x = vec3(cos(yaw), 0.0, sin(yaw));
		vec3 y = vec3(sin(yaw), 0.0, -cos(yaw));
		vec3 z = vec3(0.0, 1.0, 0.0);
		float tilt = (stable(INDEX, 26u) - 0.5) * 0.1;
		y = y * cos(tilt) + z * sin(tilt);
		if (stable(INDEX, 25u) < 0.5) {
			y = -y;
		}
		// assenta a partir da orientação do frame anterior (sem estalo ao pousar)
		vec3 px = TRANSFORM[0].xyz;
		vec3 py = TRANSFORM[1].xyz;
		float k = (spawned || dot(px, px) < 1.0e-10 || dot(py, py) < 1.0e-10) ? 1.0 : 1.0 - exp(-dt * 14.0);
		if (k < 1.0) {
			x = normalize(mix(normalize(px), x, k) + x * 1.0e-3);
			y = normalize(mix(normalize(py), y, k) + y * 1.0e-3);
			y = normalize(y - x * dot(x, y));
		}
		bx = x;
		by = y;
	} else {
		vec3 axis = normalize(vec3(stable(INDEX, 21u) - 0.5, stable(INDEX, 22u) - 0.5, stable(INDEX, 23u) - 0.5) + vec3(0.001));
		float cs = cos(spin);
		float sn = sin(spin);
		mat3 rot = mat3(
			vec3(cs + axis.x * axis.x * (1.0 - cs), axis.y * axis.x * (1.0 - cs) + axis.z * sn, axis.z * axis.x * (1.0 - cs) - axis.y * sn),
			vec3(axis.x * axis.y * (1.0 - cs) - axis.z * sn, cs + axis.y * axis.y * (1.0 - cs), axis.z * axis.y * (1.0 - cs) + axis.x * sn),
			vec3(axis.x * axis.z * (1.0 - cs) + axis.y * sn, axis.y * axis.z * (1.0 - cs) - axis.x * sn, cs + axis.z * axis.z * (1.0 - cs)));
		bx = rot[0];
		by = rot[1];
	}
	float fade = life > 0.0 ? smoothstep(0.0, 0.6, life) : 0.0;
	// comprimento pela célula; o mesmo sorteio do tau (a peça maior é a mais pesada)
	float size = mix(shape.y, shape.z, size_rnd) * fade;
	TRANSFORM[0].xyz = bx * size * shape.x;
	TRANSFORM[1].xyz = by * size;
	TRANSFORM[2].xyz = cross(bx, by) * size;
	TRANSFORM[3].xyz = life > 0.0 ? pos : vec3(0.0, -100.0, 0.0);
	VELOCITY = vel;
	CUSTOM = vec4(life, total, size_rnd, spin);
}
