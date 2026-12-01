// Desenho dos detritos leves: um retângulo de duas faces com a cor da partícula.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

void vertex() {
	// a normal aponta sempre um pouco para cima: lascas não ficam pretas de costas para a luz
	NORMAL = normalize(NORMAL + vec3(0.0, 0.6, 0.0));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
