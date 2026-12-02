// Balanço da árvore no vento da simulação, igual para a casca e para a folhagem (as
// duas superfícies têm de se mexer juntas). Os atributos vêm do TreeBuilder:
//   uv2.x   altura relativa · uv2.y  peso do galho de 1º nível
//   color   r fase do 1º nível · g peso do 2º nível · b fase do 2º nível
// Três movimentos somados:
//   1. a árvore inteira verga a favor do vento, com o quadrado da altura e da velocidade;
//   2. cada galho de 1º nível oscila com a sua fase, e cada galho de 2º nível (com o
//      tufo na ponta) oscila por cima disso com a dele;
//   3. os galhos são penteados a favor do vento.
#include "vortex_common.gdshaderinc"

const float TREE_NOMINAL_HEIGHT = 10.0;

// Vento (m/s) que a árvore sente: amostrado a 60% da altura, com uma brisa de fundo
// onde a grade está calma ou não alcança.
vec3 tree_wind(mat4 model) {
	vec3 origin = model[3].xyz;
	vec3 at = origin + model[1].xyz * (TREE_NOMINAL_HEIGHT * 0.6);
	vec3 uvw = (at - wind_box_min) / wind_box_size;
	vec3 wind = texture(wind_vel, clamp(uvw, vec3(0.0), vec3(1.0))).xyz;
	wind *= step(0.0, uvw.x) * step(uvw.x, 1.0) * step(0.0, uvw.z) * step(uvw.z, 1.0);
	float calm = 1.0 - smoothstep(2.0, 6.0, length(wind.xz));
	float puff = 0.6 + 0.4 * sin(wind_time * 0.31 + origin.x * 0.05 + origin.z * 0.03);
	wind.xz += vec2(1.7, 0.9) * puff * calm;
	return wind;
}

// Deslocamento no espaço do mundo (m).
vec3 tree_sway(mat4 model, vec3 wind, vec2 uv2, vec4 color) {
	vec3 origin = model[3].xyz;
	vec3 up = model[1].xyz;
	float height = TREE_NOMINAL_HEIGHT * length(up);
	float speed = length(wind.xz);
	vec3 dir = vec3(wind.x, 0.0, wind.z) / max(speed, 0.01);

	// rajada lenta: a árvore vai e volta em vez de ficar parada na posição vergada
	float gust = (texture(wind_noise, vec3(origin.xz * 0.013, wind_time * 0.11)).a - 0.5) * 2.0;
	float lean = min(speed * speed / 2500.0, 0.55) * (1.0 + 0.4 * gust);
	float hf = uv2.x * uv2.x;
	vec3 bend = dir * lean * height * 0.3 * hf;
	bend.y = -lean * lean * height * 0.12 * hf;

	float amp = height * 0.04 * clamp(speed / 14.0, 0.07, 1.6);
	float rate = 0.22 + speed * 0.02;
	vec3 n1 = texture(wind_noise, vec3(color.r * 7.0, wind_time * rate, origin.x * 0.11)).rgb - 0.5;
	vec3 n2 = texture(wind_noise, vec3(color.b * 13.0, wind_time * rate * 1.9, origin.z * 0.11)).rgb - 0.5;
	vec3 flutter = (n1 * uv2.y * 2.4 + n2 * color.g * 3.0) * amp;
	vec3 comb = dir * (uv2.y + color.g) * amp * 1.5 * min(speed / 20.0, 1.0);

	// só vale com a árvore em pé (presa): o corpo solto já gira de verdade
	float upright = smoothstep(0.85, 0.98, normalize(up).y);
	return (bend + flutter + comb) * upright;
}

// Galho principal que já se soltou: COLOR.a = número do galho / 16 (0 = tronco ou galho
// que não sai) e `mask` = bits dos galhos que caíram (bit 0 = galho 1). O vértice vai para
// a origem: o triângulo some sem custar fragmento (também na sombra).
bool tree_limb_gone(float limb_code, float mask) {
	int id = int(round(limb_code * 16.0));
	return id > 0 && ((int(mask) >> (id - 1)) & 1) == 1;
}
