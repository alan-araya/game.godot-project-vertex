// Chuva e granizo na GPU. Cada partícula é uma gota (ou pedra) carregada pelo vento com
// arrasto linear, a mesma equação dos detritos leves (debris.gdshader):
//     dv/dt = (vento - v) / tau - g        tau = w_t / g
// de modo que no ar parado ela cai exatamente à velocidade terminal w_t:
//   gota de chuva   6 a 9 m/s   (gotas de 2 a 5 mm: Gunn & Kinzer, 1949)
//   granizo         15 a 25 m/s (pedras de ~4 a 6 cm; faixas do NSSL citadas de memória:
//                   11 a 18 m/s para 2,5 a 4,5 cm, 20 a 32 m/s para 5 a 10 cm. Conferir.)
//
// O volume de chuva acompanha a câmera: uma caixa em volta dela, em que as partículas
// dão a volta nas laterais e renascem no topo quando tocam o chão. O sistema emite tudo
// de uma vez e nunca reinicia (como a poeira). A densidade é controlada por partícula: cada
// uma tem um sorteio fixo e só aparece onde a intensidade local da chuva passa dele.
//
// Vento: dentro da caixa da simulação, a textura de velocidade; fora dela, uma cópia
// REDUZIDA do modelo (vento ambiente com perfil logarítmico + giro de Vatistas + translação;
// sem influxo, subida nem subvórtices). É só para a chuva não parar no ar na borda da
// caixa: nenhuma força sai daqui. O modelo completo está em wind_common.glslinc e em
// tornado_model.gd.
//
// CUSTOM.x = quiques do granizo · CUSTOM.y = 1 depois do primeiro passo
shader_type particles;
render_mode disable_velocity, disable_force, keep_data;

uniform sampler3D vel_tex : filter_linear, repeat_disable;
uniform vec3 box_min = vec3(-128.0, 0.0, -128.0);
uniform vec3 box_size = vec3(256.0, 128.0, 256.0);

uniform float sim_dt = 0.0;
uniform uint frame_seed = 0u;
uniform int hail = 0;

// câmera e volume que a acompanha
uniform vec3 cam_pos = vec3(0.0);
uniform vec3 cam_vel = vec3(0.0);
uniform vec3 volume_center = vec3(0.0, 24.0, 0.0);
uniform vec3 volume_half = vec3(36.0, 24.0, 36.0);
// tempo de exposição (s): o risco é o caminho da gota, em relação à câmera, nesse tempo
uniform float exposure = 0.035;

// intensidade (0..1): fundo + reforço em volta da tempestade
// fração das gotas desenhadas (governador de qualidade): não muda quanto chove
uniform float draw_fraction = 1.0;
uniform float amount_base = 0.0;
uniform float amount_storm = 0.0;
uniform float storm_radius = 150.0;

// modelo reduzido (fora da caixa)
uniform vec3 storm_center = vec3(0.0);
uniform vec3 ambient = vec3(3.0, 0.0, 1.0);
uniform vec3 translation = vec3(0.0);
uniform float storm_mode = 0.0;
uniform float vmax = 0.0;
uniform float core_radius = 26.0;
uniform float hand = 1.0;
uniform float intensity = 1.0;
uniform float bl_delta = 1.2;
uniform float roughness_z0 = 0.1;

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

vec3 model_wind(vec3 p) {
	float z = max(p.y, 0.0);
	vec3 v = ambient * (log(max(z, roughness_z0 * 1.5) / roughness_z0) / log(10.0 / roughness_z0));
	if (storm_mode > 0.5) {
		return v * intensity;
	}
	vec2 d = p.xz - storm_center.xz;
	float r = length(d) + 1.0e-4;
	vec2 et = vec2(d.y, -d.x) / r * hand;
	float rho = r / core_radius;
	float s = z / bl_delta;
	float g = (1.0 - exp(-s)) * (1.0 + 0.4 * exp(-s * 0.25)) / 1.1316;
	float vt = vmax * g * 1.41421356 * rho / sqrt(1.0 + rho * rho * rho * rho);
	vec3 carried = translation * exp(-rho * rho / 36.0) * g;
	return (v + vec3(et.x * vt, 0.0, et.y * vt) + carried) * intensity;
}

vec3 wind_at(vec3 p) {
	vec3 uvw = (p - box_min) / box_size;
	if (any(lessThan(uvw, vec3(0.0))) || any(greaterThan(uvw, vec3(1.0)))) {
		return model_wind(p);
	}
	return textureLod(vel_tex, uvw, 0.0).xyz;
}

float local_amount(vec3 p) {
	vec2 d = p.xz - storm_center.xz;
	return clamp(amount_base + amount_storm * exp(-dot(d, d) / (storm_radius * storm_radius)), 0.0, 1.0);
}

void start() {
	vec3 r = vec3(stable(INDEX, 31u), stable(INDEX, 32u), stable(INDEX, 33u)) * 2.0 - 1.0;
	TRANSFORM = mat4(0.0);
	TRANSFORM[3] = vec4(volume_center + r * volume_half, 1.0);
	VELOCITY = vec3(0.0, -8.0, 0.0);
	CUSTOM = vec4(0.0);
	COLOR = vec4(0.0);
}

void process() {
	float dt = sim_dt;
	vec3 pos = TRANSFORM[3].xyz;
	vec3 vel = VELOCITY;
	float size_rnd = stable(INDEX, 7u);
	float bounces = CUSTOM.x;
	float w_t = (hail == 1) ? mix(15.0, 25.0, size_rnd) : mix(6.0, 9.0, size_rnd);
	float tau = w_t / 9.81;

	// a caixa de chuva anda com a câmera: quem sai por um lado entra pelo outro
	vec3 rel = pos - volume_center;
	rel.xz = mod(rel.xz + volume_half.xz, 2.0 * volume_half.xz) - volume_half.xz;
	if (rel.y > volume_half.y) {
		rel.y -= 2.0 * volume_half.y;
	}
	pos = volume_center + rel;

	if (dt > 0.0) {
		vec3 w = wind_at(pos);
		vel += ((w - vel) / tau + vec3(0.0, -9.81, 0.0)) * dt;
		pos += vel * dt;

		bool reborn = rel.y < -volume_half.y - 1.0 || CUSTOM.y < 0.5;
		if (pos.y < 0.03) {
			// O granizo quica uma ou duas vezes (restituição de gelo em chão duro ~0,4:
			// estimativa); a gota de chuva acaba ali.
			if (hail == 1 && bounces < 1.5 && vel.y < -3.0) {
				pos.y = 0.03;
				vel.y = -vel.y * (0.3 + 0.25 * rnd(INDEX, 5u));
				vel.xz = vel.xz * 0.6 + (vec2(rnd(INDEX, 6u), rnd(INDEX, 8u)) - 0.5) * 3.0;
				bounces += 1.0;
			} else {
				reborn = true;
			}
		}
		if (reborn) {
			pos.xz = volume_center.xz + (vec2(rnd(INDEX, 1u), rnd(INDEX, 2u)) * 2.0 - 1.0) * volume_half.xz;
			// no primeiro passo espalha pela altura toda; depois nasce no topo
			float top = CUSTOM.y < 0.5 ? rnd(INDEX, 3u) * 2.0 : rnd(INDEX, 3u) * 0.15;
			pos.y = max(volume_center.y + volume_half.y * (1.0 - top), 0.5);
			vel = wind_at(pos) * 0.9 + vec3(0.0, -w_t, 0.0);
			bounces = 0.0;
		}
	}

	// ---- desenho: um risco na direção da velocidade em relação à câmera ----
	float want = local_amount(pos);
	float show = step(stable(INDEX, 3u), want * draw_fraction);
	vec3 relv = vel - cam_vel;
	float speed = length(relv);
	vec3 dir = relv / max(speed, 0.01);
	vec3 to_cam = cam_pos - pos;
	float dist = length(to_cam);
	vec3 side = cross(dir, to_cam / max(dist, 0.01));
	float sl = length(side);
	side = sl > 0.02 ? side / sl : vec3(1.0, 0.0, 0.0);

	float true_width = (hail == 1) ? mix(0.018, 0.04, size_rnd) : mix(0.004, 0.008, size_rnd);
	// de longe o risco teria menos de um pixel: alarga e apaga na mesma proporção
	float width = max(true_width, dist * ((hail == 1) ? 0.0011 : 0.0008));
	float len = (hail == 1) ? clamp(speed * 0.004, width, 0.15) : clamp(speed * exposure, 0.1, 1.8);
	float alpha = min(true_width / width * 2.5, 1.0);
	// some perto demais da lente e na borda do volume (para não se ver a caixa)
	alpha *= smoothstep(1.0, 4.0, dist);
	vec3 edge = abs(pos - volume_center) / volume_half;
	alpha *= 1.0 - smoothstep(0.8, 1.0, max(edge.x, edge.z));
	// velocidade relativa quase de frente para a câmera: o risco vira um ponto
	alpha *= show * smoothstep(0.02, 0.2, sl);

	TRANSFORM[0].xyz = side * width;
	TRANSFORM[1].xyz = dir * len;
	TRANSFORM[2].xyz = cross(side, dir) * width;
	TRANSFORM[3].xyz = pos;
	if (alpha <= 0.001) {
		TRANSFORM[0].xyz = vec3(0.0);
		TRANSFORM[1].xyz = vec3(0.0);
		TRANSFORM[2].xyz = vec3(0.0);
	}
	VELOCITY = vel;
	CUSTOM = vec4(bounces, 1.0, size_rnd, 0.0);
	COLOR = vec4(1.0, 1.0, 1.0, alpha);
}
