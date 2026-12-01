// Telhado de telha asfáltica em fiadas: abas de 33 cm, 14 cm expostos por fiada, sombra
// sob a borda de cada fiada, grânulos e manchas de escorrimento. O verso do painel é
// chapa de OSB e as bordas são o rufo escuro.
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.22, 0.22, 0.24);
uniform float course = 0.14;   // exposição da fiada (m)
uniform float tab = 0.33;      // largura da aba (m)
// +1: a água desce para +z local · -1: desce para -z
instance uniform float slope_dir = 1.0;

void vertex() {
	BOX_VERTEX
}

void fragment() {
	vec3 n = v_onormal;
	vec3 albedo;
	vec3 n_obj = n;
	float rough = 0.92;
	if (n.y > 0.5) {
		float s = (v_local.z + piece_offset.z) * slope_dir + 40.0;
		float x = v_local.x + piece_offset.x;
		float row = s / course;
		float id = floor(row);
		float f = fract(row);
		float aa = clamp(1.3 - fwidth(row) * 1.6, 0.0, 1.0);
		float tx = (x + 20.0) / tab + hash11(id + piece_seed) * 7.0;
		float tab_id = floor(tx);
		float tone = hash21(vec2(tab_id, id + piece_seed * 13.0));
		// fresta entre as abas, só na parte exposta de baixo
		float slit = (1.0 - smoothstep(0.015, 0.04, min(fract(tx), 1.0 - fract(tx)))) * smoothstep(0.25, 0.4, f);
		// a fiada de cima faz sombra no começo desta
		float shadow = 1.0 - smoothstep(0.0, 0.16, f);
		float butt = smoothstep(0.9, 1.0, f);
		float granule = texture(wind_noise, vec3(x * 2.3, s * 2.3, piece_seed)).a;
		float streak = noise_c(vec3(x * 0.37 + piece_seed, s * 0.045, piece_seed * 0.71), 3.0);
		float patchy = noise_c(vec3(x * 0.06, s * 0.06, piece_seed * 0.3 + 0.2), 3.0);

		albedo = base_color * (0.82 + 0.36 * tone * aa);
		albedo *= mix(1.0, 0.45, shadow * aa) * mix(1.0, 0.5, slit * aa) * (1.0 + 0.12 * butt * aa);
		albedo *= (0.8 + 0.4 * granule) * (0.88 + 0.2 * streak);
		// líquen e poeira clareiam trechos
		albedo = mix(albedo, albedo + vec3(0.018, 0.022, 0.016), smoothstep(0.55, 0.8, patchy));
		n_obj = normalize(n + vec3(0.0, 0.0, slope_dir) * (shadow * 0.5 - butt * 0.6) * aa
			+ vec3(granule - 0.5, 0.0, 0.0) * 0.25 * aa);
	} else if (n.y < -0.5) {
		// verso: OSB (lascas de madeira prensadas)
		float flake = texture(wind_noise, vec3(v_local.x * 1.7, v_local.z * 1.7, piece_seed)).a;
		float big = texture(wind_noise, vec3(v_local.x * 0.3, v_local.z * 0.3, piece_seed + 0.5)).a;
		albedo = mix(vec3(0.36, 0.27, 0.15), vec3(0.62, 0.5, 0.3), clamp((flake - 0.5) * 2.5 + big, 0.0, 1.0));
		rough = 0.8;
	} else {
		albedo = base_color * 0.55;
	}
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(n_obj);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	AO = mix(1.0, v_vol.y, 0.6);
}

void light() {
	BOX_LIGHT
}
