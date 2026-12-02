// Materiais das peças em caixa. A malha é um cubo unitário escalado no MeshInstance3D
// (ou uma malha já em metros, com escala 1): o padrão é desenhado em metros no espaço
// do objeto, então acompanha a peça quando ela voa.
#include "vortex_common.gdshaderinc"

// semente por peça (set_instance_shader_parameter): descasa o padrão entre painéis iguais
instance uniform float piece_seed = 0.0;
// posição do painel dentro da parede ou da água do telhado (m). Com a mesma semente e
// este deslocamento, as ripas e as manchas continuam de um painel para o vizinho: não se
// vê a emenda dos painéis enquanto a casa está inteira.
instance uniform vec3 piece_offset = vec3(0.0);

varying vec3 v_local;    // posição no espaço do objeto (m)
varying vec3 v_onormal;  // normal no espaço do objeto
varying vec3 v_half;     // meias-dimensões da caixa (m)
varying vec3 v_world;
varying vec2 v_vol;      // sombra do volume: x sol, y céu

#define BOX_VERTEX \
	vec3 box_size = body_scale(MODEL_MATRIX); \
	v_local = VERTEX * box_size; \
	v_half = box_size * 0.5; \
	v_onormal = NORMAL; \
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; \
	v_vol = volume_shadow(v_world);

// Normal do objeto (com relevo) para o espaço da câmera.
#define BOX_NORMAL(n_obj) normalize(mat3(VIEW_MATRIX) * (body_rotation(MODEL_MATRIX) * (n_obj)))

// Luz direta: Lambert, atenuada pela sombra do funil e da nuvem de detritos.
#define BOX_LIGHT \
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * v_vol.x;

// Direção do raio da câmera até o fragmento, no espaço do objeto (sem escala: em metros
// como `v_local`). Serve aos efeitos de profundidade desenhados numa face plana (moldura
// atrás da chapa, cômodo atrás da janela).
#define BOX_VIEW_RAY normalize(transpose(body_rotation(MODEL_MATRIX)) * (v_world - CAMERA_POSITION_WORLD))

// Madeira crua (cantos de painel, verso de tábua): veios ao longo de `along`.
vec3 raw_wood(float along, float across, float seed) {
	float grain = texture(wind_noise, vec3(along * 0.35, across * 7.0, seed)).a;
	float blotch = texture(wind_noise, vec3(along * 0.08, across * 0.6, seed + 0.4)).a;
	return mix(vec3(0.34, 0.25, 0.15), vec3(0.62, 0.5, 0.33), clamp((grain - 0.5) * 2.2 + 0.5 + (blotch - 0.5), 0.0, 1.0));
}
