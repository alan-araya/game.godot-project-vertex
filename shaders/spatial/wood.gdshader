// Madeira: cerca de ripas, poste, caixote, tábua.
//   pickets > 0: a caixa vira uma cerca de ripas em pé de `pickets` metros de largura,
//                com pontas em bico e vãos recortados (alpha scissor); atrás dos vãos
//                aparecem as duas travessas. A colisão continua sendo a caixa inteira.
//   planks > 0:  juntas de tábua a cada `planks` metros, atravessadas ao veio (caixote).
// O veio corre ao longo do eixo y do objeto, ou do eixo mais comprido com `grain_long`.
shader_type spatial;
render_mode cull_disabled;

#include "inc/box_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.45, 0.32, 0.2);
uniform float pickets = 0.0;
uniform float planks = 0.0;
uniform bool grain_long = false;
uniform float weather = 0.4;   // 0 madeira nova · 1 cinza de tempo

void vertex() {
	BOX_VERTEX
}

void fragment() {
	vec3 n = v_onormal;
	vec3 an = abs(n);
	vec3 p = v_local;
	// eixo do veio e os dois atravessados
	float along = p.y;
	// numa face de caixa uma das duas parcelas é constante; num cilindro não há emenda
	float across = p.x + p.z;
	if (grain_long && v_half.x > v_half.y) {
		along = p.x;
		across = an.z > 0.5 ? p.y : p.z;
	}
	float tone = 0.5;
	float gap_dark = 0.0;
	if (pickets > 0.0) {
		float col = (p.x + 30.0) / pickets;
		float id = floor(col);
		float f = fract(col);
		tone = hash11(id + piece_seed * 31.0);
		// bico: a ripa afina nos 9 cm de cima; ripas de alturas um pouco diferentes
		float top = v_half.y - 0.02 - tone * 0.05;
		float tip = clamp((top - p.y) / 0.09, 0.0, 1.0);
		float half_w = 0.4 * tip;
		bool in_picket = abs(f - 0.5) < half_w && p.y < top && p.y > -v_half.y + 0.05;
		bool in_rail = abs(p.y - v_half.y * 0.45) < 0.045 || abs(p.y + v_half.y * 0.55) < 0.045;
		if (!in_picket && !in_rail) {
			discard;
		}
		if (!in_picket) {
			// travessa: veio na horizontal
			along = p.x;
			across = p.y;
			gap_dark = 0.25;
		} else {
			gap_dark = smoothstep(0.3, 0.4, abs(f - 0.5)) * 0.3;
		}
	}
	if (planks > 0.0) {
		float col = (across + 20.0) / planks;
		tone = hash11(floor(col) + piece_seed * 11.0 + an.x * 3.0 + an.y * 5.0);
		gap_dark = (1.0 - smoothstep(0.0, 0.06, min(fract(col), 1.0 - fract(col)))) * 0.55;
	}
	float grain = texture(wind_noise, vec3(across * 3.1 + tone * 5.0, along * 0.13, piece_seed + tone)).a;
	float fine = texture(wind_noise, vec3(across * 11.0, along * 0.6, tone)).a;
	float g = clamp((grain - 0.5) * 2.4 + 0.5, 0.0, 1.0);
	vec3 albedo = base_color * (0.7 + 0.5 * g) * (0.9 + 0.2 * fine) * (0.85 + 0.3 * tone);
	// madeira exposta ao tempo: puxa para o cinza, mais nos veios claros
	float grey = dot(albedo, vec3(0.33));
	albedo = mix(albedo, vec3(grey) * vec3(1.02, 1.0, 0.96), weather * (0.4 + 0.6 * g));
	albedo *= 1.0 - gap_dark;
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(FRONT_FACING ? n : -n);
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	AO = mix(1.0, v_vol.y, 0.6);
}

void light() {
	BOX_LIGHT
}
