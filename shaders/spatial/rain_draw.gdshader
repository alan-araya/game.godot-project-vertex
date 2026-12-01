// Desenho da chuva e do granizo: um risco fino, sem luz própria, somado à cena. Somar
// (em vez de misturar) dá o que se vê na chuva de verdade: riscos claros contra o fundo
// escuro e quase nada contra o céu claro.
//
// É desenhado no passe transparente, antes do raymarch do funil: a chuva que está entre a
// câmera e o funil é escurecida por ele como se estivesse atrás (limitação conhecida).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// cor da gota: a luz do céu que ela espalha (WorldEnv.SKY_COLOR) e o clarão do relâmpago
uniform vec3 tint : source_color = vec3(0.6, 0.66, 0.7);
uniform float brightness = 0.3;
uniform float flash = 0.0;
// pedra de granizo: ponto opaco e claro em vez de risco translúcido
uniform float solid = 0.0;

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = sin(UV.y * 3.14159265);
	float shape = mix(across * along, smoothstep(0.0, 0.5, across * along), solid);
	ALBEDO = tint * (brightness + flash * 2.0) * shape * COLOR.a;
}
