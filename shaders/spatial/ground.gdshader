// Chão do vilarejo: grama, ruas de asfalto em cruz e calçadas de terra, tudo
// procedural em coordenadas do mundo. A grama escurece e "deita" onde o vento é forte
// (amostra o campo de velocidade da simulação).
shader_type spatial;
render_mode cull_back;

global uniform sampler3D wind_vel : filter_linear, repeat_disable;
global uniform sampler3D wind_noise : filter_linear, repeat_enable;
global uniform vec3 wind_box_min;
global uniform vec3 wind_box_size;
global uniform float wind_time;

uniform float road_half = 3.6;
uniform float verge = 1.6;

varying vec3 world_pos;

float fbm(vec2 p) {
	return texture(wind_noise, vec3(p, 0.37)).a * 0.6 + texture(wind_noise, vec3(p * 3.7, 0.11)).a * 0.4;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = fbm(p / 41.0);
	float fine = texture(wind_noise, vec3(p / 3.1, 0.7)).a;

	// ruas: uma ao longo de x (z = 0) e outra ao longo de z (x = 0), só dentro do vilarejo
	float dx = abs(p.y);
	float dz = abs(p.x);
	float in_town = 1.0 - smoothstep(118.0, 124.0, max(abs(p.x), abs(p.y)));
	float d_road = min(dx, dz);
	float road = (1.0 - smoothstep(road_half - 0.15, road_half + 0.15, d_road)) * in_town;
	float dirt = (1.0 - smoothstep(road_half + verge * 0.4, road_half + verge + n * 1.5, d_road)) * in_town;

	vec3 grass = mix(vec3(0.085, 0.16, 0.045), vec3(0.2, 0.26, 0.07), n);
	grass = mix(grass, vec3(0.3, 0.29, 0.12), smoothstep(0.55, 0.95, fine) * 0.5);

	// vento junto ao chão: a grama deitada mostra o lado claro, em faixas que andam
	vec3 uvw = (vec3(world_pos.x, 1.5, world_pos.z) - wind_box_min) / wind_box_size;
	vec3 wind = texture(wind_vel, uvw).xyz;
	float speed = length(wind.xz);
	vec2 dir = wind.xz / max(speed, 0.01);
	float wave = texture(wind_noise, vec3((p - dir * wind_time * speed * 0.35) / 17.0, 0.5)).a;
	float flat_grass = smoothstep(8.0, 45.0, speed) * smoothstep(0.35, 0.75, wave);
	grass = mix(grass, vec3(0.33, 0.38, 0.17), flat_grass * 0.55);

	vec3 soil = mix(vec3(0.27, 0.2, 0.13), vec3(0.36, 0.29, 0.2), fine);
	vec3 asphalt = mix(vec3(0.09, 0.09, 0.095), vec3(0.14, 0.14, 0.14), fine);
	// faixa central tracejada
	float dash_x = step(dx, 0.09) * step(0.5, fract(p.x / 6.0)) * step(road_half + 2.0, dz);
	float dash_z = step(dz, 0.09) * step(0.5, fract(p.y / 6.0)) * step(road_half + 2.0, dx);
	asphalt = mix(asphalt, vec3(0.62, 0.55, 0.22), max(dash_x, dash_z));

	vec3 col = mix(grass, soil, dirt);
	col = mix(col, asphalt, road);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.8, road);
	SPECULAR = 0.25;
}
