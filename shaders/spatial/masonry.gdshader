// Concreto (fundação, degrau) e tijolo (chaminé) num shader só.
//   bricks = false: concreto moldado, com manchas, poros e marca de umidade junto ao chão
//   bricks = true : tijolo de 20 × 6,5 cm em amarração corrida, com junta de argamassa
// O concreto usa coordenadas do mundo (a fundação nunca sai do lugar); o tijolo usa as
// do objeto (a chaminé voa).
shader_type spatial;
render_mode cull_back;

#include "inc/box_common.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.5, 0.5, 0.48);
uniform bool bricks = false;

void vertex() {
	BOX_VERTEX
}

void fragment() {
	vec3 n = v_onormal;
	vec3 an = abs(n);
	vec3 albedo;
	vec3 n_obj = n;
	if (bricks) {
		float u = an.x > 0.5 ? v_local.z : v_local.x;
		float v = an.y > 0.5 ? v_local.z : v_local.y;
		float row = (v + 20.0) / 0.075;
		float id = floor(row);
		float bx = (u + 20.0) / 0.21 + mod(id, 2.0) * 0.5;
		float aa = clamp(1.3 - fwidth(row) * 1.6, 0.0, 1.0);
		float fx = fract(bx);
		float fy = fract(row);
		float mortar = 1.0 - smoothstep(0.03, 0.07, min(fx, 1.0 - fx)) * smoothstep(0.08, 0.2, min(fy, 1.0 - fy));
		float tone = hash21(vec2(floor(bx), id + piece_seed * 9.0));
		float soot = noise_c(vec3(u * 0.3, v * 0.12, piece_seed), 3.0);
		vec3 brick = base_color * (0.72 + 0.5 * tone * aa) * (0.8 + 0.3 * soot);
		albedo = mix(brick, vec3(0.5, 0.48, 0.44) * (0.8 + 0.3 * soot), mortar * aa);
		// fuligem no topo
		albedo *= mix(1.0, 0.6, smoothstep(v_half.y - 0.5, v_half.y, v_local.y));
		n_obj = normalize(n + vec3(0.0, 1.0, 0.0) * (fy - 0.5) * mortar * 0.6 * aa * (1.0 - an.y));
	} else {
		vec3 w = v_world;
		float mott = noise_c(w * 0.09, 3.0);
		float fine = texture(wind_noise, w * 0.9).a;
		float grit = texture(wind_noise, w.zxy * 3.7 + 0.3).a;
		albedo = base_color * (0.78 + 0.34 * mott) * (0.9 + 0.2 * fine) * (0.88 + 0.24 * grit);
		// umidade e terra na base, limo esverdeado nas manchas
		float damp = (1.0 - smoothstep(0.0, 0.22, w.y)) * (1.0 - an.y);
		albedo = mix(albedo, albedo * vec3(0.55, 0.56, 0.48), damp * (0.4 + 0.6 * mott));
	}
	ALBEDO = albedo;
	NORMAL = BOX_NORMAL(n_obj);
	ROUGHNESS = 0.93;
	SPECULAR = 0.25;
	AO = mix(1.0, v_vol.y, 0.6);
}

void light() {
	BOX_LIGHT
}
