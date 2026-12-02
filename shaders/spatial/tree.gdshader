// Folhagem: tufos de baixa contagem de triângulos que o shader faz parecer folha.
//   - a silhueta de cada tufo é recortada por ruído (alpha scissor só onde a superfície
//     está de lado para a câmera), o que desfaz o contorno de bola;
//   - a cor escurece para o miolo da copa e por baixo, e varia por tufo;
//   - a luz dá a volta (wrap) e atravessa a folha contra o sol;
//   - balança com o vento da simulação (inc/tree_sway.gdshaderinc) e tremula.
// Um material só para todas as árvores: a cor da folha é uniform de instância.
shader_type spatial;
// shadows_disabled: a folhagem projeta sombra mas não recebe. Num tufo de 80 faces a
// sombra própria aparece facetada; a profundidade na copa e a normal fazem esse papel.
render_mode cull_disabled, shadows_disabled;

#include "inc/tree_sway.gdshaderinc"

// (índices explícitos: a casca e a folhagem são duas superfícies da mesma instância e
// dividem a mesma tabela de uniforms de instância)
instance uniform vec3 leaf_tint : source_color, instance_index(1) = vec3(0.13, 0.22, 0.08);
// 1 = folha larga (recorte grosso) · 0 = agulha (recorte fino)
instance uniform float leaf_size : instance_index(2) = 1.0;
// fração da copa que já se foi (0 = cheia, 1 = nua): sobe o limiar do recorte, sempre
// no mesmo ruído do espaço da malha (os mesmos buracos crescem, nada pisca)
instance uniform float leaf_loss : instance_index(5) = 0.0;

varying vec3 v_obj;
varying vec2 v_vol;
varying vec2 v_leaf;   // x profundidade na copa · y tom do tufo

void vertex() {
	v_obj = VERTEX;
	v_leaf = UV;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vol = volume_shadow(world);
	vec3 wind = tree_wind(MODEL_MATRIX);
	vec3 move = tree_sway(MODEL_MATRIX, wind, UV2, COLOR);
	// tremor das folhas: ondas curtas que correm a favor do vento
	float speed = length(wind.xz);
	float shimmer = texture(wind_noise, world * 0.31 - wind * wind_time * 0.02).a - 0.5;
	move += (MODEL_NORMAL_MATRIX * NORMAL) * shimmer * 0.5 * clamp(speed / 22.0, 0.08, 1.0) * COLOR.g * 2.0;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * move;
}

void fragment() {
	// com cull_disabled o Godot inverte a normal das faces de trás: aqui vale a da malha
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	// (a normal interpolada, e não a do triângulo: num tufo de 80 faces só ela chega a
	// ficar de lado para a câmera no contorno)
	float facing = abs(dot(n, VIEW));
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(70.0, 180.0, dist);

	// três escalas de ruído no espaço da malha: ramo (~1 m), punhado de folhas (~25 cm)
	// e folha (~6 cm). O ruído de 64³ repete a cada 1/escala metros.
	float scale = mix(1.5, 0.6, leaf_size);
	vec4 clump = texture(wind_noise, v_obj * scale);
	vec4 leaf = texture(wind_noise, v_obj * scale * 3.7 + 0.37);
	float cut = (clump.a - 0.5) * 2.0 + (leaf.a - 0.5) * 2.4 + 0.5;
	// buracos por toda a copa (deixam ver os tufos de trás) e contorno bem recortado;
	// longe, o recorte fica menor que o pixel e é desligado para não cintilar
	float keep = mix(1.6, 0.38 + facing * 0.62, near) - leaf_loss * 3.2;
	if (cut > keep) {
		discard;
	}

	float depth = smoothstep(0.3, 0.95, v_leaf.x);
	vec3 albedo = leaf_tint * (0.85 + 0.25 * v_leaf.y) * (0.55 + 0.9 * leaf.a) * (0.8 + 0.4 * clump.a);
	// folhas novas na casca da copa: mais claras e amareladas
	albedo = mix(albedo, albedo * vec3(1.3, 1.22, 0.8), depth * clump.a * 0.7);
	albedo *= mix(0.45, 1.0, depth);
	// o avesso do tufo, visto pelos buracos, é o miolo escuro
	albedo *= FRONT_FACING ? 1.0 : 0.55;

	// cada folha olha para um lado: a normal é espalhada pelo campo vetorial do ruído
	vec3 scatter = (leaf.rgb - 0.5) * 1.6 + (clump.rgb - 0.5) * 0.8;
	n = normalize(n + mat3(VIEW_MATRIX) * scatter * near);
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	albedo *= mix(0.7, 1.0, up * 0.5 + 0.5);

	ALBEDO = albedo;
	NORMAL = n;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	AO = mix(1.0, v_vol.y, 0.6) * mix(0.55, 1.0, depth);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.4) / 1.4, 0.0, 1.0);
	// contra o sol a folha acende por transparência
	float through = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * clamp(0.6 - ndl, 0.0, 1.0) * 0.45;
	DIFFUSE_LIGHT += (vec3(wrap) + through * vec3(1.0, 1.15, 0.5)) * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;
}
