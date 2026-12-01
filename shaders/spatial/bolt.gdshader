// Raio: fita emissiva virada para a câmera ao longo de uma linha quebrada. A malha traz,
// por vértice, o ponto do canal (VERTEX, em metros no mundo: o nó fica na origem), a
// direção do trecho (NORMAL) e, em UV, o lado da fita (-1/+1) e o brilho do ramo.
// UV2.x = largura relativa (1 no canal principal, menos nos ramos).
//
// O canal de um raio tem centímetros; o que se vê é o ofuscamento. A fita tem 0,5 m e
// nunca menos de ~2 pixels, e o brilho passa muito de 1 para acender o glow do ambiente.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float energy = 0.0;
uniform vec3 tint : source_color = vec3(0.78, 0.86, 1.0);
uniform float width = 0.5;

varying float v_side;
varying float v_glow;

void vertex() {
	vec3 tangent = normalize(NORMAL);
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	float dist = length(to_cam);
	vec3 side = cross(tangent, to_cam / max(dist, 0.01));
	float sl = length(side);
	side = sl > 0.001 ? side / sl : vec3(1.0, 0.0, 0.0);
	float half_width = max(width * 0.5, dist * 0.0021) * UV2.x;
	VERTEX += side * UV.x * half_width;
	v_side = UV.x;
	v_glow = UV.y;
}

void fragment() {
	float core = 1.0 - abs(v_side);
	ALBEDO = tint * energy * v_glow * (4.0 + 60.0 * core * core);
}
