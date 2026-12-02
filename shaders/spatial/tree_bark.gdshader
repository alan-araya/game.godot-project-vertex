// Casca dos modelos prontos (assets/trees): textura do modelo (e normal map, se houver),
// tingida pela cor de instância, com a base escura de umidade. Balança junto com a
// folhagem (inc/tree_sway.gdshaderinc), esconde os galhos principais que já se soltaram
// (`limbs_gone`) e é cortada no plano da quebra do tronco (`trunk_cut`), como bark.gdshader.
// Um material por textura (TreeBuilder.materials); a cor é uniform de instância.
shader_type spatial;
render_mode cull_back;

#include "inc/tree_sway.gdshaderinc"

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
// cor média da textura, linear (TreeBuilder põe a do .json): a cor de instância vira a cor
// média da casca desenhada, e a textura só dá o desenho
uniform vec3 bark_ref = vec3(0.0508, 0.0299, 0.017);

// (índices explícitos: as duas superfícies dividem a tabela de uniforms de instância;
// 1 e 2 são da folhagem)
instance uniform vec3 bark_tint : source_color, instance_index(0) = vec3(0.25, 0.19, 0.14);
// Tronco partido: x = altura do corte (m, na malha nominal) · y = +1 desenha só o que
// está acima (a copa que caiu), -1 só o que está abaixo (o toco), 0 a árvore inteira.
instance uniform vec2 trunk_cut : instance_index(3) = vec2(0.0);
// bits dos galhos principais que já se soltaram (bit 0 = galho 1)
instance uniform float limbs_gone : instance_index(4) = 0.0;

varying vec2 v_vol;
varying float v_height;
varying float v_limb;   // 0 no tronco, sobe ao longo dos galhos

void vertex() {
	v_height = VERTEX.y;
	v_limb = UV2.y;
	v_vol = volume_shadow((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 moved = VERTEX + inverse(mat3(MODEL_MATRIX)) * tree_sway(MODEL_MATRIX, tree_wind(MODEL_MATRIX), UV2, COLOR);
	VERTEX = tree_limb_gone(COLOR.a, limbs_gone) ? vec3(0.0) : moved;
}

void fragment() {
	// (o toco é só tronco e raiz: galho baixo que nasce abaixo do corte some com a copa)
	if ((v_height - trunk_cut.x) * trunk_cut.y < 0.0 || (trunk_cut.y < 0.0 && v_limb > 0.004)) {
		discard;
	}
	vec3 tex = texture(bark_albedo, UV).rgb;
	vec3 albedo = tex * clamp(bark_tint / max(bark_ref, vec3(0.003)), vec3(0.2), vec3(3.0));
	// base úmida e escura
	albedo *= mix(0.6, 1.0, smoothstep(0.0, 0.9, v_height));
	ALBEDO = albedo;
	if (has_normal) {
		NORMAL_MAP = texture(bark_normal, UV).rgb;
		NORMAL_MAP_DEPTH = 1.2;
	}
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	float lum = dot(tex, vec3(0.3, 0.55, 0.15));
	AO = mix(1.0, v_vol.y, 0.6) * mix(0.75, 1.0, smoothstep(0.05, 0.35, lum));
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;
}
