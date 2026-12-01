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
## Raio horizontal do volume desenhado (m).
const RENDER_RADIUS := 900.0

## Direção de onde vem a luz do sol (vetor unitário apontando para o sol).
const SUN_DIR := Vector3(-0.56, 0.33, 0.76)

## `sor`: varreduras do SOR vermelho-preto da pressão (o padrão; `jacobi` são as iterações
## do solver antigo, que ficou como `--pressure=jacobi` para comparar). `steps`, `scale` e
## `max_width`: passos, escala e largura máxima do raymarch. O resto são quantidades de
## partículas. Sem `--q` quem escolhe o preset é AutoQuality.
const PRESETS: Dictionary = {
	"low": {"grid": Vector3i(96, 48, 96), "jacobi": 20, "sor": 8, "steps": 40, "scale": 0.5, "max_width": 800, "dust": 20000, "leaves": 2000, "rain": 8000, "hail": 300},
	"medium": {"grid": Vector3i(128, 64, 128), "jacobi": 24, "sor": 8, "steps": 56, "scale": 0.5, "max_width": 960, "dust": 40000, "leaves": 4000, "rain": 16000, "hail": 600},
	"high": {"grid": Vector3i(192, 96, 192), "jacobi": 30, "sor": 8, "steps": 72, "scale": 0.6, "max_width": 1152, "dust": 80000, "leaves": 6000, "rain": 32000, "hail": 1000},
	"ultra": {"grid": Vector3i(224, 112, 224), "jacobi": 24, "sor": 8, "steps": 96, "scale": 0.66, "max_width": 1280, "dust": 140000, "leaves": 8000, "rain": 56000, "hail": 1600},
}


static func preset(preset_name: String) -> Dictionary:
	var key := preset_name if PRESETS.has(preset_name) else "high"
	var q: Dictionary = PRESETS[key].duplicate()
	q["name"] = key
	return q


static func cell_size(grid: Vector3i) -> float:
	return BOX_SIZE.x / float(grid.x)
