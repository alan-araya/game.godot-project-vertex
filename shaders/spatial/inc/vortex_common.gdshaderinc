// Comum aos materiais da cena: os uniforms globais da simulação de vento, a sombra do
// volume (funil e nuvem de detritos) e as contas de "caixa em metros" das peças.
//
// Os globais são declarados em project.godot ([shader_globals]) e setados em main.gd.

global uniform sampler3D wind_vel : filter_linear, repeat_disable;
global uniform sampler3D wind_noise : filter_linear, repeat_enable;
// metade da resolução da grade: r = fração do sol que chega · g = oclusão do céu
global uniform sampler3D wind_shadow : filter_linear, repeat_disable;
global uniform vec3 wind_box_min;
global uniform vec3 wind_box_size;
global uniform vec3 wind_sun_dir;
global uniform float wind_time;
// quanto o chão já molhou com a chuva (0 seco .. 1 encharcado): RainParticles.wetness
global uniform float rain_wet;

// O kernel light_shadow.comp marcha 110 m na direção do sol a partir de cada célula.
const float SHADOW_REACH = 110.0;

// Sombra do volume num ponto do mundo: x = fração da luz direta do sol que chega,
// y = fração da luz do céu. Encadeia três leituras ao longo do raio do sol (cada
// uma cobre 110 m), o que leva a sombra do funil até ~330 m de distância.
vec2 volume_shadow(vec3 world) {
	vec3 p = vec3(world.x, max(world.y, 1.5), world.z);
	vec2 result = vec2(1.0);
	// ponto fora da caixa: a sombra continua. Avança pelo raio do sol até a face por onde
	// ele entra na caixa (se entrar) e lê dali em diante.
	vec3 lo = wind_box_min + vec3(1.0);
	vec3 hi = wind_box_min + wind_box_size - vec3(1.0);
	bool outside = any(lessThan(p, lo)) || any(greaterThan(p, hi));
	if (outside) {
		vec3 inv = 1.0 / (wind_sun_dir + vec3(1.0e-5));
		vec3 t0 = (lo - p) * inv;
		vec3 t1 = (hi - p) * inv;
		vec3 tmin = min(t0, t1);
		vec3 tmax = max(t0, t1);
		float enter = max(max(tmin.x, tmin.y), tmin.z);
		float leave = min(min(tmax.x, tmax.y), tmax.z);
		if (enter < 0.0 || enter > leave) {
			return result;
		}
		p += wind_sun_dir * (enter + 0.5);
	}
	for (int k = 0; k < 3; k++) {
		vec3 uvw = (p - wind_box_min) / wind_box_size;
		if (any(lessThan(uvw, vec3(0.0))) || any(greaterThan(uvw, vec3(1.0)))) {
			break;
		}
		vec4 s = texture(wind_shadow, uvw);
		result.x *= s.r;
		if (k == 0 && !outside) {
			result.y = s.g;
		}
		p += wind_sun_dir * SHADOW_REACH;
	}
	return result;
}

// Ruído escalar (fbm periódico de 64³) com o contraste esticado em volta de 0,5.
float noise_c(vec3 p, float gain) {
	return clamp((texture(wind_noise, p).a - 0.5) * gain + 0.5, 0.0, 1.0);
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Rotação do corpo sem a escala (a malha de caixa é um cubo unitário escalado).
mat3 body_rotation(mat4 model) {
	return mat3(normalize(model[0].xyz), normalize(model[1].xyz), normalize(model[2].xyz));
}

vec3 body_scale(mat4 model) {
	return vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
}
