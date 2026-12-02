// Folhagem dos modelos prontos (assets/trees): cartões com o atlas de folha do modelo,
// recortados pelo alpha (alpha scissor, também na sombra).
//   - a cor do atlas é tingida pela cor de instância (relativa à cor média do atlas);
//   - escurece para o miolo da copa (CUSTOM0.x) e por baixo;
//   - a normal do cartão foi puxada para a radial da copa no Blender: a luz enxerga um
//     volume só, e não cada cartão chapado;
//   - a luz dá a volta (wrap) e atravessa a folha contra o sol;
//   - balança com o vento da simulação: cada cartão copia os canais do galho que o
//     sustenta (inc/tree_sway.gdshaderinc) e tremula pouco;
//   - copa que rala: o cartão some quando o sorteio dele (CUSTOM0.y) fica abaixo de
//     `leaf_loss`; some também com o galho principal que se soltou (`limbs_gone`).
shader_type spatial;
// shadows_disabled: projeta sombra mas não recebe (a sombra própria de cartão em cartão
// pisca com o balanço; a profundidade na copa faz esse papel), como a folhagem procedural.
render_mode cull_disabled, shadows_disabled;

#include "inc/tree_sway.gdshaderinc"

uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// cor média do atlas, linear (o TreeBuilder converte a do .json, que é sRGB)
uniform vec3 leaf_mean = vec3(0.023, 0.027, 0.016);

instance uniform vec3 leaf_tint : source_color, instance_index(1) = vec3(0.13, 0.22, 0.08);
// 1 = folha larga · 0 = agulha (só muda o tremor)
instance uniform float leaf_size : instance_index(2) = 1.0;
instance uniform float limbs_gone : instance_index(4) = 0.0;
// fração da copa que já se foi (0 = cheia, 1 = nua)
instance uniform float leaf_loss : instance_index(5) = 0.0;

varying vec2 v_leaf;   // x profundidade na copa · y sorteio do cartão
varying vec2 v_vol;

void vertex() {
	v_leaf = CUSTOM0.xy;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vol = volume_shadow(world);
	vec3 wind = tree_wind(MODEL_MATRIX);
	vec3 move = tree_sway(MODEL_MATRIX, wind, UV2, COLOR);
	// tremor: onda longa (o cartão inteiro anda quase junto e não estica)
	float speed = length(wind.xz);
	float shimmer = texture(wind_noise, world * 0.12 - wind * wind_time * 0.01).a - 0.5;
	move += (MODEL_NORMAL_MATRIX * NORMAL) * shimmer * 0.3 * clamp(speed / 22.0, 0.08, 1.0) * COLOR.g * mix(0.6, 1.0, leaf_size);
	bool gone = CUSTOM0.y < leaf_loss || tree_limb_gone(COLOR.a, limbs_gone);
	VERTEX = gone ? vec3(0.0) : VERTEX + inverse(mat3(MODEL_MATRIX)) * move;
}

void fragment() {
	vec4 tex = texture(leaf_albedo, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// com cull_disabled o Godot inverte a normal das faces de trás: aqui vale a da malha
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float depth = smoothstep(0.25, 0.95, v_leaf.x);
	vec3 tint = clamp(leaf_tint / max(leaf_mean, vec3(0.005)), vec3(0.3), vec3(3.0));
	vec3 albedo = tex.rgb * mix(vec3(1.0), tint, 0.85);
	// folhas novas na borda da copa: um pouco mais claras e amareladas
	albedo = mix(albedo, albedo * vec3(1.2, 1.15, 0.85), depth * 0.5);
	albedo *= mix(0.5, 1.0, depth);
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	albedo *= mix(0.72, 1.0, up * 0.5 + 0.5);

	ALBEDO = albedo;
	NORMAL = n;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	AO = mix(1.0, v_vol.y, 0.6) * mix(0.6, 1.0, depth);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.45) / 1.45, 0.0, 1.0);
	// contra o sol a folha acende por transparência
	float through = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * clamp(0.6 - ndl, 0.0, 1.0) * 0.55;
	DIFFUSE_LIGHT += (vec3(wrap) + through * vec3(1.0, 1.15, 0.5)) * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;
}
