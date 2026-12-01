// Cabos entre os postes. Uma malha só para todos os vãos: quatro fitas ao longo de um
// parâmetro t (0 no poste A, 1 no poste B); a posição sai toda daqui.
//
//  catenária   y(x) = a·(cosh(L/2a) - cosh(x/a)) abaixo da corda, com a = L / (8·flecha/L):
//              a curva de um fio pesado pendurado pelas pontas. Flecha de 2,5% do vão
//              (rede de distribuição: 1 a 3%; estimativa).
//  balanço     o fio gira em torno da corda até o arrasto do vento equilibrar o peso:
//              tan(θ) = ½·ρ·C_d·d·U² / (m·g), com C_d = 1,0, d = 12 mm, m = 0,3 kg/m
//              (cabo de alumínio de rede de baixa tensão; estimativa) → tan(θ) = U²/408.
//              U é o vento da simulação no ponto, na direção perpendicular ao vão.
//  ruptura     quando um dos postes cai o fio solta daquele lado: fica pendurado no outro
//              poste, levado pelo vento, com o resto deitado no chão. Sem física: é uma
//              mistura de duas formas ao longo de 1,6 s. Com os dois postes no chão, some.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "inc/vortex_common.gdshaderinc"

// pontas do vão: o centro da cruzeta de cada poste, na altura dos isoladores (m, mundo)
instance uniform vec3 span_a = vec3(0.0, 8.6, 0.0);
instance uniform vec3 span_b = vec3(26.0, 8.6, 0.0);
// x = 0 inteiro · 1 soltou de A (pendura em B) · 2 soltou de B (pendura em A)
// y = segundos desde a ruptura · z = sumiço (0..1), quando os dois postes caíram
instance uniform vec3 snap = vec3(0.0);

const float SAG = 0.025;
const float BLOWOUT = 408.0;
const float RADIUS = 0.008;

vec3 sim_wind(vec3 p) {
	return textureLod(wind_vel, (p - wind_box_min) / wind_box_size, 0.0).xyz;
}

// Fio pendurado em `top` com `s` metros de comprimento até o ponto: desce inclinado pelo
// vento e o que sobra deita no chão na direção `along`.
vec3 hanging(vec3 top, vec3 along, float s, vec3 wind) {
	vec2 push = wind.xz * length(wind.xz) / BLOWOUT;
	float pl = length(push);
	push = pl > 3.0 ? push * (3.0 / pl) : push;
	vec3 down = normalize(vec3(push.x, -1.0, push.y));
	float reach = (top.y - 0.05) / max(-down.y, 0.05);
	if (s <= reach) {
		// a ponta solta chicoteia: ondas que correm pelo fio, maiores longe do isolador
		vec3 across = normalize(cross(down, vec3(0.3, 1.0, 0.2)));
		float whip = texture(wind_noise, vec3(s * 0.11 - wind_time * 0.9, top.x * 0.13, top.z * 0.07)).a - 0.5;
		vec3 q = top + down * s + across * whip * min(s * 0.3, 3.0) * min(pl, 1.0);
		q.y = max(q.y, 0.05);
		return q;
	}
	vec3 foot = top + down * reach;
	return foot + normalize(vec3(along.x, 0.0, along.z) + vec3(push.x, 0.0, push.y) * 0.3) * (s - reach);
}

vec3 wire(float t, float offset) {
	vec3 chord = span_b - span_a;
	float len = length(chord);
	vec3 dir = chord / len;
	vec3 lateral = normalize(cross(vec3(0.0, 1.0, 0.0), dir));
	vec3 a = span_a + lateral * offset;
	vec3 b = span_b + lateral * offset;
	vec3 p0 = mix(a, b, t);
	vec3 wind = sim_wind(p0);

	float ca = len / (8.0 * SAG);
	float sag = ca * (cosh(len / (2.0 * ca)) - cosh((t - 0.5) * len / ca));
	float un = dot(wind, lateral);
	float theta = atan(un * abs(un) / BLOWOUT);
	// rajadas: cada fio treme com fase própria quando o vento aperta
	float flutter = texture(wind_noise, vec3(t * 0.7 + offset, wind_time * 0.35, offset * 3.1)).a - 0.5;
	theta += flutter * 0.5 * smoothstep(6.0, 30.0, length(wind));
	vec3 p = p0 + (vec3(0.0, -1.0, 0.0) * cos(theta) + lateral * sin(theta)) * sag;

	if (snap.x > 0.5) {
		float k = clamp(snap.y / 1.6, 0.0, 1.0);
		k = k * k * (3.0 - 2.0 * k);
		vec3 q = snap.x < 1.5 ? hanging(b, -dir, (1.0 - t) * len, wind) : hanging(a, dir, t * len, wind);
		p = mix(p, q, k);
	}
	return p;
}

void vertex() {
	float t = UV.x;
	vec3 p = wire(t, UV2.x);
	vec3 ahead = wire(min(t + 0.02, 1.0), UV2.x);
	vec3 behind = wire(max(t - 0.02, 0.0), UV2.x);
	vec3 tangent = normalize(ahead - behind + vec3(1.0e-5, 0.0, 0.0));
	vec3 to_cam = CAMERA_POSITION_WORLD - p;
	float dist = length(to_cam);
	vec3 side = cross(tangent, to_cam / max(dist, 0.01));
	float sl = length(side);
	side = sl > 0.001 ? side / sl : vec3(1.0, 0.0, 0.0);
	// de longe o fio teria menos de um pixel: engrossa para não piscar
	float half_width = max(RADIUS, dist * 0.00055) * (1.0 - snap.z);
	VERTEX = p + side * UV.y * half_width;
}

void fragment() {
	ALBEDO = vec3(0.035, 0.035, 0.04);
}
