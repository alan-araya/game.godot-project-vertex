// Casca de árvore: sulcos ao longo do tronco e dos galhos, manchas de líquen e a base
// escura de umidade. Usa o UV do TreeBuilder (x em volta, y em metros ao longo) e
// balança junto com a folhagem (inc/tree_sway.gdshaderinc).
// Um material só para todas as árvores: a cor da casca é uniform de instância.
shader_type spatial;
render_mode cull_back;

#include "inc/tree_sway.gdshaderinc"

instance uniform vec3 bark_tint : source_color, instance_index(0) = vec3(0.24, 0.18, 0.13);
// Tronco partido: x = altura do corte (m, na malha nominal) · y = +1 desenha só o que
// está acima (a copa que caiu), -1 só o que está abaixo (o toco), 0 a árvore inteira.
// (os índices 1 e 2 são da folhagem: as duas superfícies dividem a tabela)
instance uniform vec2 trunk_cut : instance_index(3) = vec2(0.0);

varying vec2 v_vol;
varying float v_height;
varying float v_limb;   // 0 no tronco e nas raízes, sobe ao longo dos galhos

void vertex() {
	v_height = VERTEX.y;
	v_limb = UV2.y;
	v_vol = volume_shadow((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * tree_sway(MODEL_MATRIX, tree_wind(MODEL_MATRIX), UV2, COLOR);
}

void fragment() {
	// (o toco é só tronco e raiz: galho baixo que nasce abaixo do corte some com a copa)
	if ((v_height - trunk_cut.x) * trunk_cut.y < 0.0 || (trunk_cut.y < 0.0 && v_limb > 0.004)) {
		discard;
	}
	// multiplicadores inteiros em x: o ruído é periódico e a volta fecha sem emenda
	float ridge = texture(wind_noise, vec3(UV.x * 3.0, UV.y * 0.2, 0.3)).a;
	float fine = texture(wind_noise, vec3(UV.x * 9.0, UV.y * 0.8, 0.7)).a;
	float furrow = smoothstep(0.4, 0.6, ridge * 0.65 + fine * 0.35);
	vec3 albedo = bark_tint * mix(0.42, 1.2, furrow);
	float lichen = smoothstep(0.58, 0.72, texture(wind_noise, vec3(UV.x * 2.0, UV.y * 0.11, 0.9)).a);
	albedo = mix(albedo, vec3(0.3, 0.32, 0.25) * (0.7 + 0.5 * fine), lichen * 0.4);
	albedo *= mix(0.55, 1.0, smoothstep(0.0, 0.9, v_height));

	// relevo dos sulcos a partir da derivada na tela (a malha não tem tangentes)
	float dist = length(VERTEX);
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(furrow) * r1 + dFdy(furrow) * r2);
	float strength = 0.035 * (1.0 - smoothstep(15.0, 60.0, dist));

	ALBEDO = albedo;
	NORMAL = normalize(abs(det) * NORMAL - strength * grad);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	AO = mix(1.0, v_vol.y, 0.6) * mix(0.75, 1.0, furrow);
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;
}
