// Copa de árvore: balança com o vento da simulação (amostra o campo de velocidade na
// posição da árvore) e ganha relevo de folhagem por ruído.
shader_type spatial;
render_mode cull_back, diffuse_lambert;

global uniform sampler3D wind_vel : filter_linear, repeat_disable;
global uniform sampler3D wind_noise : filter_linear, repeat_enable;
global uniform vec3 wind_box_min;
global uniform vec3 wind_box_size;
global uniform float wind_time;

uniform vec3 leaf_color : source_color = vec3(0.15, 0.3, 0.1);
uniform float tree_height = 10.0;
uniform float base_offset = 4.0;

varying float shade;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	// folhagem: empurra os vértices para fora com ruído
	float bump = texture(wind_noise, world / 3.3).a;
	VERTEX += NORMAL * (bump - 0.4) * 0.9;
	shade = bump;

	// vento no meio da copa: a árvore verga na direção dele (mais no topo) e treme
	vec3 uvw = (origin - wind_box_min) / wind_box_size;
	vec3 wind = texture(wind_vel, clamp(uvw, vec3(0.0), vec3(1.0))).xyz;
	float inside = step(0.0, uvw.x) * step(uvw.x, 1.0) * step(0.0, uvw.z) * step(uvw.z, 1.0);
	wind *= inside;
	float speed = length(wind.xz);
	float lean = min(speed * speed / 2500.0, 0.55);
	float flutter = (texture(wind_noise, world / 5.0 + vec3(wind_time * 0.6)).a - 0.5) * min(speed / 18.0, 1.0);
	vec3 bend_world = vec3(wind.x, 0.0, wind.z) / max(speed, 0.01) * (lean + flutter * 0.25) * tree_height * 0.3;
	bend_world.y = -lean * lean * tree_height * 0.12;
	// só vale com a árvore em pé (presa): o corpo solto já gira de verdade
	float upright = smoothstep(0.85, 0.98, (MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).y);
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * bend_world) * upright;
}

void fragment() {
	ALBEDO = leaf_color * (0.55 + shade * 0.9);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
