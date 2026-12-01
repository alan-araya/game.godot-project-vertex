// Cor lisa com um pouco de sujeira, para tudo o que não tem padrão próprio (carros,
// móveis, lixeiras, guarnições). Existe para que essas peças também escureçam sob o
// funil e a nuvem de detritos (wind_shadow), como o resto da cena.
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.6, 0.6, 0.6);
uniform float roughness = 0.85;
uniform float metallic = 0.0;

void vertex() {
	BOX_VERTEX
}

void fragment() {
	float grime = noise_c(v_local * 0.23 + vec3(piece_seed), 2.5);
	float fine = texture(wind_noise, v_local * 1.9 + vec3(piece_seed)).a;
	ALBEDO = base_color * (0.88 + 0.2 * grime) * (0.96 + 0.08 * fine);
	ROUGHNESS = clamp(roughness + (grime - 0.5) * 0.2, 0.04, 1.0);
	METALLIC = metallic;
	SPECULAR = 0.45;
	AO = mix(1.0, v_vol.y, 0.6);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;
	// brilho do sol nas superfícies lisas (lataria, vidro)
	vec3 h = normalize(LIGHT + VIEW);
	float gloss = 1.0 - ROUGHNESS;
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, h), 0.0, 1.0), 8.0 + 120.0 * gloss * gloss) * gloss * gloss * ndl * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;
}
