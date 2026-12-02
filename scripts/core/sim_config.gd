class_name SimConfig
extends RefCounted
## Constantes do domínio e presets de qualidade. Unidades SI em todo o projeto:
## metros, segundos, quilogramas, newtons, pascais. 1 unidade do Godot = 1 m.

## Caixa da simulação de vento (m). A proporção 2:1:2 é obrigatória: as células
## têm de ser cúbicas (o solver usa um único h).
const BOX_MIN := Vector3(-128.0, 0.0, -128.0)
const BOX_SIZE := Vector3(256.0, 128.0, 256.0)

## Passo fixo da simulação de vento (s).
const SIM_DT := 1.0 / 60.0

## Ar ao nível do mar, 20 °C (kg/m³).
const RHO_AIR := 1.2
const GRAVITY := 9.81

## Grade reduzida da velocidade que volta para a CPU (forças nos corpos rígidos).
const PROBE_SIZE := Vector3i(64, 32, 64)

## Base da nuvem (m): acima do topo da caixa. O funil visível é a superfície onde a
## queda de pressão do vórtice iguala a pressão hidrostática até a base da nuvem.
const CLOUD_BASE := 220.0
## Topo do volume desenhado (m): a camada de nuvem tem esta espessura acima da base.
const RENDER_TOP := 400.0
## Alcance da marcha do volume (m): além disso a camada de nuvem já sumiu na névoa
## (a transmissão da névoa a 3,2 km é de ~6%, e a nuvem some aos poucos nos últimos 20%).
const RENDER_RADIUS := 3200.0

## Direção de onde vem a luz do sol (vetor unitário apontando para o sol).
const SUN_DIR := Vector3(-0.56, 0.33, 0.76)

## Os `steps` do raymarch já não são um número fixo de amostras por trecho: definem o passo
## (1,45 / steps da distância, com mínimo de 180 / steps metros). O `ultra` desceu de 96 para
## 80 na reforma das nuvens (dez/2026): com a luz por amostra o volume custa mais, e a 96 o
## EF5 caía abaixo de 60 fps e passava a dar dois passos de vento por frame.
## `sor`: varreduras do SOR vermelho-preto da pressão (o padrão; `jacobi` são as iterações
## do solver antigo, que ficou como `--pressure=jacobi` para comparar). `steps`, `scale` e
## `max_width`: passos, escala e largura máxima do raymarch. O resto são quantidades de
## partículas. Sem `--q` quem escolhe o preset é AutoQuality.
const PRESETS: Dictionary = {
	"low": {"grid": Vector3i(96, 48, 96), "jacobi": 20, "sor": 8, "steps": 40, "scale": 0.5, "max_width": 800, "dust": 20000, "leaves": 2000},
	"medium": {"grid": Vector3i(128, 64, 128), "jacobi": 24, "sor": 8, "steps": 56, "scale": 0.5, "max_width": 960, "dust": 40000, "leaves": 4000},
	"high": {"grid": Vector3i(192, 96, 192), "jacobi": 30, "sor": 8, "steps": 72, "scale": 0.6, "max_width": 1152, "dust": 80000, "leaves": 6000},
	"ultra": {"grid": Vector3i(224, 112, 224), "jacobi": 24, "sor": 8, "steps": 72, "scale": 0.6, "max_width": 1152, "dust": 140000, "leaves": 8000},
}


static func preset(preset_name: String) -> Dictionary:
	var key := preset_name if PRESETS.has(preset_name) else "high"
	var q: Dictionary = PRESETS[key].duplicate()
	q["name"] = key
	return q


## Pós-processamento e luz da cena por preset (aplicado por WorldEnv.apply_post; o
## governador de qualidade só tira, nunca liga: WorldEnv.limit_post). Nada disto mexe na
## física nem no volume; é tudo imagem. Chaves:
##   aa            anti-aliasing: none, fxaa, smaa, taa, msaa2, msaa4
##   ssao          oclusão de ambiente de tela (0/1) · ssao_q qualidade 0 (muito baixa) a 4 (ultra)
##                 · ssao_half 1 = meia resolução
##   ssil          luz indireta de tela (0/1) · ssil_q qualidade 0..4 · ssil_half meia resolução
##   sdfgi         iluminação global por campo de distância (0/1)
##   ssr           reflexos de tela (0/1)
##   shadow_soft   filtro da sombra do sol, 0 (duro) a 5 (ultra) · sun_angle tamanho angular do
##                 sol (graus; > 0 liga a penumbra que cresce com a distância, PCSS)
##   atlas         lado do atlas de sombras · shadow_dist alcance das sombras (m)
##   glow          brilho em volta do que passa do limiar HDR (0/1) · glow_intensity, glow_bloom,
##                 glow_threshold (limiar HDR)
##   exposure_auto exposição automática (0/1) · debanding (0/1)
##   contrast, saturation   ajustes de cor depois do tone mapping
## "antes" é o perfil de todos os presets até dez/2026 (para comparar: --post=antes).
const POST_BASE: Dictionary = {
	"aa": "smaa", "ssao": 1, "ssao_q": 2, "ssao_half": 1, "ssil": 0, "ssil_q": 2, "ssil_half": 1,
	"sdfgi": 0, "ssr": 0, "shadow_soft": 3, "sun_angle": 0.0, "atlas": 4096, "shadow_dist": 340.0,
	"glow": 1, "glow_intensity": 0.25, "glow_bloom": 0.02, "glow_threshold": 1.0,
	"exposure_auto": 0, "debanding": 0, "contrast": 1.08, "saturation": 0.94,
}
## low e medium ficam no perfil de antes. high e ultra ganham o que melhora a LUZ e coube no
## orçamento (tabela e descartados em docs/DESEMPENHO.md, seção 10): oclusão de ambiente em
## qualidade alta, luz indireta de tela (a parede ao sol devolve luz para o chão e para a casa
## vizinha) e debanding no céu escuro. O ultra fica igual ao high: no EF5 ele já estava no
## limite de 50 fps antes destes efeitos. A penumbra do sol (PCSS, sun_angle) ficou disponível
## por --post e no painel: mudou pouco na imagem e o custo não se separou do ruído.
## TAA e MSAA ficaram de fora: o TAA apaga a chuva desenhada na composição do volume e o MSAA
## não alisa o volume nem a vegetação (que é alpha) e custa nos 4 mil objetos.
const POST: Dictionary = {
	"low": {},
	"medium": {},
	"high": {"ssao_q": 3, "ssil": 1, "ssil_q": 2, "debanding": 1},
	"ultra": {"ssao_q": 3, "ssil": 1, "ssil_q": 2, "debanding": 1},
}


## Perfil de pós-processamento: o do preset por cima do básico, e por cima disso o texto de
## `--post` (um nome de preset ou "antes", e/ou pares chave=valor separados por vírgula).
static func post_profile(preset_name: String, override: String = "") -> Dictionary:
	var p: Dictionary = POST_BASE.duplicate()
	var base_name := preset_name
	var pairs: Array[PackedStringArray] = []
	for token in override.split(",", false):
		var kv := token.split("=")
		if kv.size() == 1:
			base_name = kv[0]
		elif kv.size() == 2:
			pairs.append(kv)
	if base_name != "antes" and POST.has(base_name):
		p.merge(POST[base_name], true)
	for kv in pairs:
		if not p.has(kv[0]):
			push_warning("--post: chave desconhecida: " + kv[0])
			continue
		if p[kv[0]] is String:
			p[kv[0]] = kv[1]
		elif p[kv[0]] is int:
			p[kv[0]] = int(kv[1])
		else:
			p[kv[0]] = float(kv[1])
	p["name"] = base_name
	return p


static func cell_size(grid: Vector3i) -> float:
	return BOX_SIZE.x / float(grid.x)
