// Desenho dos detritos leves: um retângulo de duas faces com a cor da partícula.
// Folha que a árvore perdeu (COLOR.a < 1, ver debris.gdshader): o retângulo desenha o
// sprite recortado do atlas de folha do modelo (assets/trees/leaf_sprites.png, três
// células: duas folhas de carvalho e um raminho de junípero), tingido pela cor da copa.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D leaf_sprites : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_sprites = false;
// cor média dos sprites: a cor da copa substitui a deles
uniform vec3 sprite_mean = vec3(0.17, 0.19, 0.13);

varying float v_cell;

void vertex() {
	// a normal aponta sempre um pouco para cima: lascas não ficam pretas de costas para a luz
	NORMAL = normalize(NORMAL + vec3(0.0, 0.6, 0.0));
	// célula do sprite: folha larga sorteia entre as duas de carvalho pelo tamanho fixo da
	// partícula (INSTANCE_CUSTOM.z); raminho de agulha usa a terceira
	v_cell = COLOR.a < 0.25 ? step(0.5, INSTANCE_CUSTOM.z) : 2.0;
}

void fragment() {
	vec3 albedo = COLOR.rgb;
	if (has_sprites && COLOR.a < 0.75) {
		vec4 tex = texture(leaf_sprites, vec2((UV.x + v_cell) / 3.0, UV.y));
		if (tex.a < 0.5) {
			discard;
		}
		albedo = tex.rgb * clamp(COLOR.rgb / sprite_mean, vec3(0.4), vec3(2.6));
	}
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
}
