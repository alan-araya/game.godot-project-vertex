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
uniform vec4 event_color[8];   // rgb · a = 1 lasca, 0 folha larga, 0,5 raminho de agulha
uniform ivec2 event_range[8];  // primeiro índice, quantidade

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

void start() {
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = vec3(0.0, -100.0, 0.0);
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(0.0, 1.0, stable(INDEX, 7u), stable(INDEX, 9u) * 6.28);
	COLOR = vec4(0.4, 0.33, 0.25, 1.0);
}

void process() {
	float dt = sim_dt;
	vec3 pos = TRANSFORM[3].xyz;
	vec3 vel = VELOCITY;
	float life = CUSTOM.x - dt;
	float total = CUSTOM.y;
	float size_rnd = stable(INDEX, 7u);
	// tempo de resposta: partículas grandes são mais pesadas e seguem menos o vento
	float tau = mix(0.15, 1.2, size_rnd * size_rnd);
	// folha (COLOR.a < 1): leve, cai a 1,2 a 2 m/s no ar parado (tau = w_t / g)
	bool leafy = COLOR.a < 0.75;
	if (leafy) {
		tau = mix(0.12, 0.2, size_rnd);
	}

	if (life <= 0.0 && dt > 0.0) {
		life = 0.0;
		pos = vec3(0.0, -100.0, 0.0);
		vel = vec3(0.0);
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
					COLOR.a = event_color[e].a;
				}
			}
		} else if (stable(INDEX, 21u) < active_fraction && rnd(INDEX, 11u) < dt * 1.5) {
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
				// terra, palha, folha
				float tone = rnd(INDEX, 17u);
				vec3 soil = mix(vec3(0.22, 0.16, 0.1), vec3(0.42, 0.35, 0.24), tone);
				vec3 leaf = mix(vec3(0.12, 0.2, 0.06), vec3(0.35, 0.33, 0.12), tone);
				COLOR.rgb = rnd(INDEX, 18u) < 0.3 ? leaf : soil;
				COLOR.a = 1.0;
			}
		}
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
	float spin = CUSTOM.w + dt * (1.0 + length(vel) * 0.6) * (0.5 + size_rnd);
	vec3 axis = normalize(vec3(stable(INDEX, 21u) - 0.5, stable(INDEX, 22u) - 0.5, stable(INDEX, 23u) - 0.5) + vec3(0.001));
	float cs = cos(spin);
	float sn = sin(spin);
	mat3 rot = mat3(
		vec3(cs + axis.x * axis.x * (1.0 - cs), axis.y * axis.x * (1.0 - cs) + axis.z * sn, axis.z * axis.x * (1.0 - cs) - axis.y * sn),
		vec3(axis.x * axis.y * (1.0 - cs) - axis.z * sn, cs + axis.y * axis.y * (1.0 - cs), axis.z * axis.y * (1.0 - cs) + axis.x * sn),
		vec3(axis.x * axis.z * (1.0 - cs) + axis.y * sn, axis.y * axis.z * (1.0 - cs) - axis.x * sn, cs + axis.z * axis.z * (1.0 - cs)));
	float fade = life > 0.0 ? smoothstep(0.0, 0.6, life) : 0.0;
	float size = mix(0.12, 0.55, size_rnd) * (burst == 1 ? 1.5 : 1.0) * fade;
	if (leafy) {
		// punhado de folhas: 0,2 a 0,4 m (o sprite tem uma ou duas folhas)
		size = mix(0.2, 0.4, size_rnd) * fade;
	}
	TRANSFORM[0].xyz = rot[0] * size;
	TRANSFORM[1].xyz = rot[1] * size * (leafy ? 1.0 : 0.6);
	TRANSFORM[2].xyz = rot[2] * size;
	TRANSFORM[3].xyz = life > 0.0 ? pos : vec3(0.0, -100.0, 0.0);
	VELOCITY = vel;
	CUSTOM = vec4(life, total, size_rnd, spin);
}
