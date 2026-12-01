# Project Vortex

Simulador de tornado e furacão em tempo real, em Godot 4.8. Um campo de vento 3D roda na GPU
(compute shaders) sobre um vilarejo procedural em que tudo é destrutível: as casas se desfazem em
painéis, árvores são arrancadas, cercas, postes e carros saem voando no mesmo campo de vento que
desenha o funil.

![Tornado EF3 atravessando o vilarejo](docs/media/ef3-rua.png)

Inspirado no [Project Dracarys](https://github.com/alan-araya/game.godot-fire-simulation) (simulação de
fogo), do qual herda a base de compute do Godot (`GpuKit`), o ruído 3D e a estrutura do raymarch.

## O que tem de real

- **Vórtice de Vatistas** com pressão do equilíbrio ciclostrófico em forma fechada, influxo e corrente
  ascendente que fecham a continuidade, camada limite com o vento máximo a ~4 m do chão, subvórtices
  de sucção e translação.
- **Solver euleriano na GPU** (advecção, confinamento de vorticidade, projeção de pressão, obstáculos),
  relaxado para o modelo analítico: o tornado é imposto, as esteiras e a turbulência são simuladas.
- **O funil é física**: condensa onde a queda de pressão iguala a pressão hidrostática até a base da
  nuvem. Tornado fraco não tem funil até o chão; o forte vira cunha.
- **Dano calibrado pela Escala Fujita Melhorada**: cada peça da casa falha no vento do seu Grau de Dano
  (telhado ~53 m/s, paredes ~60 m/s), com carga de vento no estilo ASCE 7 e falha progressiva em grafo
  de suporte.
- **Detritos com aerodinâmica de placa**: força normal por face, autorrotação, Magnus e decolagem do
  chão. Um carro de 1500 kg desliza com ~49 m/s e só decola com ~88 m/s, como nos ensaios publicados.
- **Atmosfera**: chuva e granizo carregados pelo mesmo campo de vento (gota a 6–9 m/s, pedra a
  15–25 m/s), chão que molha, relâmpago com raio ramificado e trovão atrasado pela distância, cabos
  em catenária que balançam e arrebentam, e som sintetizado em código (rugido, vento, chuva, madeira).
- **Testado**: 94 verificações da física sem GPU e um autoteste que compara o solver da GPU com o
  modelo analítico (erro médio do perfil tangencial: 6%).

Fórmulas, fontes e resultados dos testes: [docs/FISICA.md](docs/FISICA.md).
Levantamento bruto da pesquisa: [docs/pesquisa/](docs/pesquisa/). O que falta: [docs/ROADMAP.md](docs/ROADMAP.md).

![Cunha de um EF5](docs/media/ef5-cunha.png)

![Raio ao lado do funil](docs/media/fase4-raio.png)

![Chuva levada pelo vento e cabos entre os postes](docs/media/fase4-chuva.png)

## Rodar

Precisa do Godot 4.8 (testado no 4.8-beta3), renderizador Forward+ (Vulkan) e uma GPU dedicada.

```powershell
& "D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe" --path .
```

Sem argumentos abre a **tela inicial**: escolha tornado EF0–EF5 ou furacão de categoria 1–5 e o preset
de qualidade, com a cena já rodando ao fundo. Qualquer argumento de cena (`--ef`, `--hurricane`,
`--shot`, `--selftest`, `--profile`, `--quit-after`) pula a tela.

![Tela inicial](docs/media/fase4-menu.png)

Com opções (depois de `--`):

```powershell
& "D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe" --path . -- --ef=5 --q=high --cam=cinema
```

| Opção | Efeito |
|---|---|
| `--ef=0..5` | classe do tornado (padrão 3) |
| `--hurricane=0..5` | modo furacão: vento reto com rajadas, categoria Saffir-Simpson |
| `--q=low\|medium\|high\|ultra` | resolução da grade (padrão `high`, 192×96×192) |
| `--detail=1\|2` | casas em paredes inteiras (1) ou em painéis de ~2,7 m (2, padrão) |
| `--still --at=x,z` | tornado parado num ponto |
| `--cam=wide\|street\|chase\|top\|cinema\|close` | câmera inicial |
| `--time-scale=0.25` | câmera lenta |
| `--seed=N` | outro vilarejo |
| `--menu` / `--no-menu` | força ou dispensa a tela inicial |
| `--panel` | já abre com o painel de ajustes |
| `--mute` / `--sound` | sem som / com som (execuções com `--selftest`, `--quit-after` ou `--quit-after-shot` já começam mudas) |
| `--rain=X`, `--hail=X` | quantidade de chuva (0 desliga, 1 padrão) e granizo fixo (0 a 1; sem isso, cai em episódios) |
| `--no-rain`, `--no-cables` | desliga a chuva e o granizo, ou os cabos dos postes |
| `--lightning-at=S[,graus,m]` | força um raio aos S segundos (rumo e distância opcionais) |

### Controles

| Tecla | Ação |
|---|---|
| `0` a `5` | classe EF (ou categoria, no modo furacão) |
| `T` / `U` | tornado / furacão |
| setas | dirigir o tornado |
| `P` | parar ou soltar o tornado |
| mouse, roda, botão direito | girar, aproximar, deslocar a câmera |
| `F` / `C` | seguir o tornado / câmera automática |
| espaço, `[` `]` | pausa, câmera lenta |
| `R` | refazer o vilarejo |
| `G` | painel de ajustes ao vivo (sliders do modelo, do solver, da imagem, da chuva e do som) |
| `M` | som ligado / desligado |
| `H`, `Esc` | esconder o painel, sair |
| `Enter` | na tela inicial: começar |

![Painel de ajustes](docs/media/fase4-painel.png)

## Testes

```powershell
& "D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe" --headless --path . --script tools/run_tests.gd
```

```powershell
& "D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe" --path . -- --q=medium --selftest
```

O primeiro confere o modelo do vórtice, as cargas de vento, a falha progressiva, as regras de quebra e
as contas da atmosfera (sem GPU). O segundo roda o solver com um tornado parado e compara com o modelo
analítico.

## Desempenho

Medido em 01/12/2026 numa RTX 4060 Laptop (8 GB), janela 1600×900, tornado EF3 sobre o vilarejo
(13 casas, 770 peças):

| Preset | Grade | Células | fps | GPU por passo: velocidade + densidade |
|---|---|---|---|---|
| `low` | 96×48×96 | 0,4 M | ~360 | 0,6 ms (só velocidade) |
| `medium` | 128×64×128 | 1,0 M | ~300 | não medido |
| `high` | 192×96×192 | 3,5 M | 76–108 | 8,1 + 1,4 ms |
| `ultra` | 224×112×224 | 5,6 M | ~48 | 11,0 + 1,7 ms |

O raymarch custa de 1,1 a 2,1 ms e a física dos corpos rígidos (Jolt) de 2 a 6 ms. A linha do `high`
é a da fase 4 (com chuva, cabos e som); as outras são da fase 1. Chuva, granizo, cabos e som juntos
custaram 5% de fps no `high`; o script de som leva 0,03 ms por frame.

## Estrutura

```
scripts/wind/     modelo do vórtice, solver, sonda GPU→CPU, raymarch
scripts/world/    peças, estruturas, cargas de vento, detritos, vilarejo
scripts/fx/       partículas na GPU (detritos, chuva, granizo) e o raio
scripts/audio/    mixagem do som
scripts/ui/       HUD, painel de ajustes, tela inicial
shaders/compute/  solver e raymarch (GLSL)
assets/audio/     sons gerados por tools/gen_audio.py (nenhum asset de terceiros)
tools/            testes, gerador de áudio e utilitários
docs/             física, pesquisa, roadmap
```

O guia para trabalhar no código (arquitetura e armadilhas) está em [CLAUDE.md](CLAUDE.md).
