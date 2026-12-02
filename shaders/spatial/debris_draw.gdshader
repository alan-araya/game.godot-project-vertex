// Desenho dos detritos leves: um retângulo de duas faces com uma célula do atlas de detritos
// (assets/textures/debris_atlas.png, gerado por tools/gen_debris_atlas.py: 8 × 4 células de
// 128 px). A célula vem do alpha da cor da partícula (debris.gdshader: (célula + 0,5) / 64,
// + 0,5 se cai como folha); o retângulo já tem a proporção da célula.
//
// Cor (CELL_LOOK, espelho de DebrisSprites.CELLS): tinta 0 = a do sprite (com ±15% por
// partícula) · 1 = sprite cinza vezes a cor da partícula (folha pela copa, telha pelo telhado)
// · 2 = só o que é cinza recebe a cor (a tinta); a madeira crua da quebra fica como está.
// Verso: folha mais clara e baça, tinta mostra madeira, o resto um pouco mais escuro.
// Luz: Lambert com a sombra do volume (wind_shadow) na luz direta e no céu, translucidez nas
// folhas contra o sol, brilho só no vidro, no plástico e no molhado (rain_wet).
// Tamanho mínimo na tela (MIN_PX): de longe o detrito de 5 cm não some entre os pixels.
// Pousada (centro abaixo de 7 cm): o retângulo é levado para o canto mais baixo ficar 1,2 a
// 2,2 cm acima do chão (nada de z-fighting com o chão nem canto enterrado).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

#include "inc/vortex_common.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_atlas = false;

// tamanho mínimo de um detrito na tela (pixels)
const float MIN_PX = 1.8;
const float MAX_GROW = 6.0;

// tinta × 8 + efeitos (1 folha translúcida · 2 vidro · 4 plástico): espelho de DebrisSprites.CELLS
const int CELL_LOOK[32] = int[](9, 9, 9, 9, 1, 1, 1, 9, 0, 0, 0, 0, 0, 0, 0, 16, 8, 8, 8, 16, 16, 0, 0, 4, 2, 2, 0, 0, 0, 1, 0, 8);

varying flat int v_cell;
varying vec2 v_vol;
varying float v_sun;
varying float v_var;
varying float v_leaf;
varying float v_gloss;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 ax = MODEL_MATRIX[0].xyz;
	vec3 ay = MODEL_MATRIX[1].xyz;
	float sz = max(length(ax), length(ay));
	v_cell = clamp(int(fract(COLOR.a * 2.0) * 32.0), 0, 31);
	v_vol = vec2(1.0);
	v_var = 0.85 + 0.3 * fract(INSTANCE_CUSTOM.z * 7.31 + INSTANCE_CUSTOM.y * 0.37);
	if (sz > 1.0e-5) {
		// de longe cresce até ocupar MIN_PX (metros por pixel na distância do centro)
		float meters_px = length(o - CAMERA_POSITION_WORLD) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		float grow = clamp(MIN_PX * meters_px / sz, 1.0, MAX_GROW);
		VERTEX = o + (VERTEX - o) * grow;
		if (o.y < 0.07) {
			float low = 0.5 * (abs(ax.y) + abs(ay.y)) * grow;
			VERTEX.y += 0.012 + 0.01 * fract(INSTANCE_CUSTOM.z * 13.7) - (o.y - low);
		}
		v_vol = volume_shadow(o);
	}
	// a normal aponta um pouco para cima: lasca de lado não fica preta
	NORMAL = normalize(NORMAL + vec3(0.0, 0.35, 0.0));
}

void fragment() {
	int look = CELL_LOOK[v_cell];
	int tint = look / 8;
	int fx = look % 8;
	vec3 albedo = COLOR.rgb;
	float alpha = 1.0;
	if (has_atlas) {
		vec2 cell = vec2(float(v_cell % 8), float(v_cell / 8));
		vec4 tex = texture(atlas, (cell + UV) / vec2(8.0, 4.0));
		alpha = tex.a;
		vec3 paint = tex.rgb * COLOR.rgb * 2.0;
		if (tint == 1) {
			albedo = paint;
		} else if (tint == 2) {
			float sat = max(tex.r, max(tex.g, tex.b)) - min(tex.r, min(tex.g, tex.b));
			albedo = mix(paint, tex.rgb * v_var, smoothstep(0.03, 0.09, sat));
		} else {
			albedo = tex.rgb * v_var;
		}
		if (!FRONT_FACING) {
			if ((fx & 1) != 0) {
				// verso da folha: nervuras salientes, mais clara e baça
				albedo = mix(albedo, vec3(dot(albedo, vec3(0.3, 0.59, 0.11))), 0.3) * 1.2;
			} else if (tint == 2) {
				// verso da tábua pintada e do revestimento: madeira crua
				albedo = vec3(0.42, 0.3, 0.17) * (0.6 + 0.8 * dot(tex.rgb, vec3(0.33)));
			} else {
				albedo *= 0.8;
			}
		}
	}
	// molhado: escurece o que absorve (terra, papel, madeira); o vidro não muda
	float wet = rain_wet * (((fx & 2) != 0) ? 0.0 : 1.0);
	albedo *= 1.0 - 0.3 * wet;
	ALBEDO = albedo;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	bool glass = (fx & 2) != 0;
	ROUGHNESS = glass ? 0.08 : ((fx & 4) != 0 ? 0.3 : mix(0.95, 0.45, wet));
	SPECULAR = glass ? 0.6 : 0.25;
	AO = mix(1.0, v_vol.y, 0.6);
	v_sun = v_vol.x;
	v_leaf = float(fx & 1);
	v_gloss = glass ? 1.0 : ((fx & 4) != 0 ? 0.35 : 0.25 * wet);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// folha contra o sol: um pouco da luz passa (translucidez, sem atravessar a sombra do volume)
	float diff = max(ndl, 0.0) + v_leaf * max(-ndl, 0.0) * 0.45;
	DIFFUSE_LIGHT += diff * ATTENUATION * LIGHT_COLOR / PI * v_sun;
	if (v_gloss > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), mix(30.0, 120.0, step(0.9, v_gloss))) * v_gloss * 2.0;
		SPECULAR_LIGHT += spec * max(ndl, 0.0) * ATTENUATION * LIGHT_COLOR * v_sun;
	}
}
