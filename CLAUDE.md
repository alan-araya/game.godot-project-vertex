# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## O que é

**Project Vortex**: simulador de tornado e furacão em tempo real (Godot 4.8, GDScript + compute shaders).
Um campo de vento 3D roda na GPU sobre um vilarejo procedural destrutível: casas que se desfazem em
painéis, árvores, cercas, postes, carros e detritos que voam no mesmo campo de vento que é desenhado.

Não é jogo. O que importa é a **física do vento e do dano**, com fórmulas publicadas, calibradas pela
Escala Fujita Melhorada e conferidas por testes. Projeto irmão (e origem do `GpuKit`, do ruído e do
raymarch): `D:\Godot Global\GodotFireDemo` (Project Dracarys). Na dúvida sobre a API de compute do
Godot 4.8, o `CLAUDE.md` de lá tem 21 armadilhas já resolvidas.

Texto do projeto (comentários, HUD, docs, commits) em **português do Brasil, com acentuação**.
Unidades **SI em tudo**: 1 unidade do Godot = 1 m; m/s, kg, N, Pa.

## Comandos

Godot: `D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe` (o MCP `godot` usa o mesmo).
Abaixo, `godot` é esse executável; os argumentos depois de `--` são do projeto (lista completa no topo
de `scripts/main.gd`).

- **Depois de criar ou renomear um `class_name`**: `godot --path . --headless --import` (refaz o cache de classes).
- **Rodar**: `godot --path .` · abre a tela inicial (escolha da tempestade e do preset). Com qualquer um
  de `--ef`, `--hurricane`, `--shot`, `--selftest`, `--profile`, `--quit-after` a tela não aparece e roda
  o tornado EF3. `--menu` e `--no-menu` forçam.
- **Preset**: sem `--q` ele é escolhido pela GPU (`AutoQuality.choose`: palpite pelo nome + 12 passos do
  solver medidos na partida, ~0,2 s) e o governador de qualidade fica ligado. **Para medir ou comparar,
  passe sempre `--q=high`** (ou outro): isso desliga os dois. `--governor=0|1` força o governador e
  `--governor-test=40` o faz descer os 4 degraus como se o fps fosse 40.
- **Testes sem GPU** (modelo do vórtice, cargas de vento, falha progressiva, regras de quebra, atmosfera, câmera, chuva, perfis de pós-processamento, folhas e galhos das árvores; 158 verificações):
  `godot --headless --path . --script tools/run_tests.gd` · sai com código 0 se passou.
  Não há como rodar um teste só: comente as chamadas em `_run()`.
- **Autoteste da GPU** (solver contra o modelo analítico, tornado parado, sem vilarejo):
  `godot --path . -- --q=medium --selftest` · imprime `SELFTEST PASSOU/FALHOU`, código de saída 0/1.
  Rode também com `--q=high`. Referência (SOR, 01/12/2026): erro de perfil 5,5% no `medium` e 5,8% no
  `high`; divergência depois da projeção 0,039 e 0,044 1/s.
- **Screenshot**: `-- --ef=3 --shot=<png absoluto> --shot-after=20 --quit-after-shot`
  Série numa execução: `--shot=<base.png> --shot-times=14,20,26 --quit-after-shot` grava `<base>_<t>.png`.
  O tornado nasce em x = -230 e leva ~14 s para chegar às primeiras casas.
- **Medir**: `-- --profile=4 --quit-after=30 > logs/x.log 2>&1` imprime a cada 4 s fps, passos/s, tempo
  de GPU entre as marcas `wind:*` e a linha `WORLD` (peças soltas, no ar, dano, vento). `--diag` soma a
  divergência antes/depois da projeção (leitura síncrona: trava o frame, só para medir).
  `--debug-debris` imprime a peça com a maior força/peso. Mande para arquivo e leia o arquivo.
  A linha `PERF` traz `physics` e `physics méd/pico` (o monitor do Godot, que é o **maior** tick do
  último segundo, não a média), `pior frame`, `fps int` (o fps do intervalo inteiro), `p99` e
  `engasgos`, todos pelo relógio de verdade; a `DESENHO` traz chamadas de desenho, primitivas, objetos,
  o passo do Jolt e o tempo médio do frame com e sem tick de física (a diferença é o custo médio de um
  tick); a `WORLD` traz quebras, pedaços vivos, impactos de míssil, vidros, árvores partidas e o custo
  do script do `DebrisManager` por tick, separado em estruturas, peças e limpeza.
  Cada frame acima de 40 ms sai numa linha `ENGASGO` com o que aconteceu desde o anterior (`--hitches`
  liga só isso; `--hitch-ms=X` muda o limiar). `--marks` separa o tempo de GPU da velocidade por etapa
  (`wind:forces`, `wind:confine`, `wind:divergence`, `wind:pressure`, `wind:project`, `wind:dens_sources`).
  `--pressure=jacobi|sor` e `--iters=N` trocam o solver da pressão; `--env=shadows=0,ssao=0,glow=0,
  splits=2,shadow_dist=200,atlas=2048` desliga partes da cena. **Neste PC, ponha `--screen 0` antes do
  `--`** (armadilha 33). Números de referência e o que já foi tentado: `docs/DESEMPENHO.md`.
- **Exportar** (Windows): `godot --headless --path . --export-release "Windows Desktop" build/ProjectVortex.exe`.
  O `export_presets.cfg` não é versionado: os passos para recriá-lo estão no README. O executável roda
  com os mesmos argumentos (`build/ProjectVortex.console.exe -- --ef=3 --profile=4` mostra a saída).
- **Destruição fina**: `--debug-breaks` imprime cada quebra, míssil, vidro e árvore partida com a posição
  (serve para apontar a câmera; **não meça desempenho com ele**, ver armadilha 22). `--no-breaks` e
  `--no-missiles` desligam a quebra por impacto e o míssil de vento, para comparar.
- **Atmosfera e som (fase 4)**: a linha `SOM` do `--profile` traz o custo do script de som por frame,
  o nível (dB) de cada camada, as vozes ocupadas e os eventos tocados e descartados; a `ATMOSFERA`
  traz chuva e granizo na câmera, chão molhado, raios e cabos arrebentados. `--mute`/`--sound`,
  `--rain=X`, `--hail=X`, `--no-rain`, `--no-cables`, `--panel` (abre o painel de ajustes),
  `--lightning-at=S[,graus,m]` e `--lightning-hold=S` (raio forçado e seguro aceso, para screenshot),
  `--menu-test=ef|hurricane,N,preset` ("clica" em começar depois de 2 s: testa os dois caminhos da
  tela inicial), `--panel-test` (mexe nos sliders por código e imprime o resultado).
- **Atlas dos detritos leves**: `python tools/gen_debris_atlas.py --preview` refaz
  `assets/textures/debris_atlas.png` (8 × 4 células de 128 px, Pillow + NumPy, semente fixa) e a prévia
  `docs/media/sujeira-atlas.png`; depois `godot --path . --headless --import`. O `.import` do atlas é
  VRAM com mipmaps e `preserve_alpha_test_coverage` (se o arquivo sumir, o Godot o recria sem mipmaps:
  acerte à mão).
- **Áudio**: `python tools/gen_audio.py` refaz os 20 `.wav` de `assets/audio/` e imprime pico, RMS e
  espectro de cada um (reimporte depois). `--audio-dump=<wav>` grava a saída do Master (funciona com
  `--mute`) e `python tools/check_audio_dump.py <wav>` confere pico, RMS, clipping e faixas por
  janela de 4 s. É assim que o som é validado: ninguém ouve numa execução automática.
- Cena: `--ef=0..5`, `--hurricane=0..5`, `--still --at=x,z`, `--start=x,z --heading=graus`, `--detail=1|2`,
  `--seed=N`, `--cam=wide|street|chase|top|cinema|close|trees`, `--cam-at=x,y,z --cam-to=x,y,z` (câmera
  livre para conferir um detalhe), `--no-village`, `--no-volume`, `--no-particles`, `--time-scale=0.25`, `--hud=0`.
- **Câmera por roteiro** (ninguém segura o mouse numa execução automática): `--cam-test="t:comando;..."`
  executa comandos no tempo e imprime a pose antes de cada um (`CAM-TEST ...`). Atalhos: `core`, `out`,
  `wide`, `street`, `top`, `chase`, `cinema`, `follow=0|1`, `move=direita,cima,frente` (eixos
  segurados), `look=px/s,px/s`, `boost=0|1`, `speed=m/s`, `print`. Eventos de verdade, pelo caminho
  de entrada do Godot (`Input.parse_input_event`): `key=W,1`, `btn=right,1`, `mouse=dx,dy`, `wheel=±N`.
  `btn=right,1` captura o mouse de verdade: solte com `btn=right,0` no mesmo roteiro. `--cam-speed=X`
  e `--cam-sens=X` mudam a velocidade base e a sensibilidade do olhar.
- Parâmetro sem editar código: `--set=chave=valor,...` (chaves de `WindSim.u`) e `--look=chave=valor,...`
  (chaves de `WindVolumeEffect.look`).
- Saídas locais (`shots/`, `logs/`) estão no `.gitignore`. Imagem que vai para a documentação: `docs/media/`.

## Arquitetura

O fluxo de dados, que só se entende lendo vários arquivos:

```
TornadoModel (CPU)  ──parâmetros──▶  WindSim (GPU, 60 passos/s)  ──textura 3D──▶  raymarch, partículas, materiais
   modelo analítico                    solver euleriano + relaxamento                 (lêem a textura direto na GPU)
        ▲                                       │ sonda 64×32×64 (leitura assíncrona)
        │ mesmo modelo, em GDScript             ▼
        └──────────────  WindProbe (CPU)  ──vento num ponto──▶  DebrisManager ──▶ Structure / Piece (Jolt)
                                                                       │ peça solta
                                                                       ▼
                                                   ObstacleMap ──alturas──▶ WindSim (o vento passa onde a casa caiu)
```

- **Campo alvo + solver (`scripts/wind/`, `shaders/compute/`)**. O vórtice é um modelo analítico
  (Vatistas n=2 no tangencial, par influxo/subida que fecha a continuidade, camada limite, subvórtices,
  translação) escrito **duas vezes**: `target_wind()` em `inc/wind_common.glslinc` e
  `TornadoModel.wind_at()` em GDScript. O solver (advecção semi-Lagrangiana → forças → vorticidade →
  confinamento → divergência → pressão por SOR vermelho-preto → projeção, grade colocada; no `high` a
  velocidade custa 3,4 ms de GPU por passo e a densidade 1,9) não gera o tornado sozinho: ele
  **relaxa para o alvo** (`wind_forces.comp`, "nudging") e acrescenta o que o modelo não tem
  (obstáculos, turbulência, advecção). Longe do eixo o relaxamento é fraco e o solver manda.
- **Funil visível = física, não arte**. Condensa onde `déficit de pressão ≥ ρ·g·(z_base − z)`. Essa
  condição aparece em dois lugares que têm de concordar: `cs_funnel()` em
  `shaders/compute/inc/cloud_shape.glslinc` (incluído por `dens_sources.comp` e por `volume_march.comp`:
  antes eram duas cópias) e `TornadoModel.funnel_radius()`. O que é arte em volta dela (nuvem-parede,
  erosão da borda, núcleo oco, fenda clara, névoa) está em `docs/FISICA.md`, seção 3.1.
- **Vento → CPU**. `wind_probe.comp` reduz a velocidade para 64×32×64 e `WindProbe` lê de volta com
  `texture_get_data_async` a cada 3 frames (atraso medido: 0 a 2 passos). As forças nos corpos rígidos
  saem daí, não do modelo; o modelo só responde fora da caixa e antes da primeira leitura.
- **Dano (`scripts/world/`)**. `Structure` é um grafo de suporte: cada `Piece` tem ligações com peso;
  resistência = `strength × ligações restantes / total`; carga de `Aero.attached_load` (q·A·coeficiente
  no estilo ASCE 7, mais a fração `K_VENT` do déficit de pressão do núcleo). A resistência é calibrada
  para a peça falhar exatamente no seu `v_fail` (constantes `V_*` em `village.gd`, tiradas dos Graus de
  Dano da escala EF). Peça sem caminho até o chão cai junto.
- **Peças soltas**. `DebrisManager` (um nó só, sem script por corpo) recalcula a força em rodízio (20 Hz)
  e a deixa em `constant_force`/`constant_torque`: pressão normal por par de faces da caixa, centro de
  pressão a barlavento (autorrotação), Magnus, sustentação de objeto no chão e rajadas abaixo da grade.
  A árvore troca de coeficientes ao se soltar (`Aero.free_tree_cn`, `Piece.lift_k = 0`: copa porosa).
- **Qualidade automática (`scripts/core/auto_quality.gd`, fase 5)**. `choose()` roda na partida, antes de
  montar a simulação, e só quando não há `--q`. O governador (`update()`, chamado pelo `main` com o tempo
  real do frame) desce um degrau de `LEVELS` quando o fps mediano de 3 s fica abaixo de 50; quem aplica
  é `Main._apply_quality_level` (`WindVolumeEffect.set_detail`, `DustParticles.set_fraction`,
  `WorldEnv.debug_set`). A grade do solver nunca muda em execução. A chuva não entra: não é mais partícula.
- **Destruição fina (`scripts/world/fracture.gd`)**. As regras são funções puras em `Fracture` (os testes
  as chamam direto); quem as aplica é o `DebrisManager`, sem sinal de contato nem script por corpo:
  a cada atualização do rodízio ele compara a velocidade da peça solta com a da atualização anterior, e
  o que a força do vento e a gravidade não explicam é o impulso de um contato (`Fracture.contact_dv`).
  Daí saem a **quebra** (painel, empena, cerca e galpão viram tábuas e placas: `Fracture.shatter`, que
  cria os corpos novos com o material e o padrão da peça de origem) e o **míssil de vento** (o detrito
  rápido procura por caixa a peça presa em que bateu e tira `health` dela: `Structure.hit`). Pelo vento
  saem o **vidro** (`Structure._glass_by_wind`: a janela é um enfeite com o uniform de instância
  `glass_broken`, e a casa passa a `breached`) e a **árvore partida** (`Fracture.tree_mode` decide na
  criação entre tronco e raiz; `Fracture.snap_tree` deixa um toco estático e corta o desenho da mesma
  malha no shader da casca com `trunk_cut`).
- **Desenho**. `WindVolumeEffect` é um `CompositorEffect` pós-transparente: raymarch → filtro temporal →
  composição no buffer HDR. O volume inteiro (funil, nuvem-parede, base da nuvem, scud) sai de **uma
  função de densidade** (`inc/cloud_shape.glslinc` + `cloud_fine()` em `volume_march.comp`), analítica,
  com o ruído de nuvem `WindSim.cloud_tex` (Perlin-Worley 96³, `cloud_noise_gen.comp`). Dentro da caixa
  o condensado do solver entra como **perturbação** da borda (diferença para `cs_equilibrium()`), com
  peso que cai a zero sob o topo da caixa: não há emenda em y = 128 m. A poeira só existe no solver.
  A luz do condensado é toda analítica (sombra até o sol em 4 amostras de `cloud_coarse()`, sombra da
  camada de nuvem por `deck_sun()`, ambiente vindo do horizonte); a `shadow_tex` do solver só entra
  para a poeira (canal b) e para a cena. A névoa de distância é `atmosphere()` em
  `inc/volume_common.glslinc`, aplicada na composição à cena e ao céu. Partículas (`debris.gdshader`) e materiais (`ground`, `tree`, `bark`) amostram `wind_vel`.
- **Detritos leves (`scripts/fx/`, dez/2026)**. Dois `GPUParticles3D` com o mesmo par de shaders: a
  poeira (`DustParticles`, nasce no chão onde o vento passa do limiar) e os eventos (`BurstParticles`:
  peça que se solta, quebra, vidro, telha, folhas, raminhos). Cada partícula é um retângulo com uma
  célula do atlas (`assets/textures/debris_atlas.png`). O emissor passa a **categoria**
  (`DebrisSprites.Cat`: folha, agulha, madeira, graveto, telhado, parede, interior, pintado, vidro,
  chão, alvenaria, objeto) no alpha da cor do evento; `debris.gdshader` sorteia uma das 8 células da
  categoria (`POOL`), põe a proporção e o comprimento da célula (`CELL_SHAPE`, de 4 cm a 60 cm) e grava a
  célula no alpha da cor da partícula; `debris_draw.gdshader` tinge (`CELL_LOOK`: nada, tudo, ou só o
  cinza do sprite), faz o verso, a translucidez da folha, o brilho do vidro e do molhado e a sombra do
  volume. No chão a partícula **deita** (assenta em ~0,1 s), a vida corre a 1/10 (eventos) ou 1/12
  (60% da poeira) e o desenho encosta o canto mais baixo a 1,2–2,2 cm do chão. O **rastro**
  (`GroundLitter`) é um mapa 64 × 64 do maior vento a 2 m (sonda, 4 linhas por frame), lido pelo
  `ground.gdshader` (uniform global `ground_litter`) para sujar a grama e o asfalto.
- **Materiais da cena (`shaders/spatial/`)**. Tudo procedural, sem textura em disco (só as árvores modelo usam as do `assets/trees`): `siding` (ripas),
  `shingles` (telha), `masonry` (concreto e tijolo), `wood` (cerca, poste, caixote), `opening` (janela e
  porta numa caixa só), `paint` (cor lisa), `ground`, `tree` + `bark`. Todos incluem
  `inc/vortex_common.gdshaderinc` (os uniforms globais e `volume_shadow()`); os de caixa incluem
  `inc/box_common.gdshaderinc`, que desenha o padrão **em metros no espaço do objeto** (acompanha a peça
  que voa). O céu é `shaders/sky/storm_sky.gdshader`.
- **Casa em camadas (dez/2026, só shader e enfeite)**. A peça continua uma caixa; o desenho é que
  sabe o que tem dentro dela. `inc/frame_common.gdshaderinc` tem a obra de madeira (montante 2×6 a cada
  40,6 cm, caibro a cada 61 cm, OSB, lã de vidro, gesso) e duas funções que fazem o grosso:
  `frame_hit()`/`frame_look()` (estrutura vista pelo lado aberto, com profundidade exata para tiras:
  o raio da câmera em espaço do objeto vem de `BOX_VIEW_RAY`) e `interior_finish()` (gesso pintado com
  rodapé, tomadas, quadros e a janela ou a porta vista de dentro). `siding` desenha fora, dentro e a
  seção nas bordas (`mode` 0 parede externa, 1 galpão/trailer, 2 parede interna; `inner_side` 1 = sótão
  da empena); `shingles` desenha o OSB entre caibros por baixo e a seção nas bordas; `opening` desenha
  o cômodo atrás do vidro (`room_behind`, "interior mapping"); `slab.gdshader` é a laje: soleira tratada
  com chumbadores, soleira da parede interna, marcas de divisórias só de desenho e o piso de cada cômodo
  (`slab_rooms`, uniform de instância). Tinta de dentro, ripa e cômodos saem de `Village._house_vis`.
- **Sombra do volume na cena**. `main.gd` expõe `WindSim.shadow_tex` como o uniform global `wind_shadow`
  (r = sol, g = céu). `volume_shadow()` encadeia três leituras de 110 m ao longo do raio do sol e os
  shaders multiplicam a luz direta por ela na função `light()`.
- **Câmera (`scripts/scene/free_camera.gd`)**. `FreeCamera` é de voo livre (WASD/QE, Shift, roda =
  velocidade, botão direito = olhar com o mouse capturado), com a órbita como modo alternativo (botão
  esquerdo, em volta do ponto olhado: `focus_for()` escolhe o eixo do tornado ou o chão). O estado é
  a própria pose (`pos`, `yaw`, `pitch`); os modos automáticos escrevem nela: `set_cinematic()` (tecla
  C), `fly_to()` (teclas N, V, F1 a F4: `Main.go_view`) e a carona (`carry` + `anchor`, tecla F: a
  câmera sofre a mesma translação do tornado e continua livre). Limites só em `clamp_position()`
  (chão a 0,6 m, teto a 600 m, raio de 1500 m). O `main` chama `camera.update()` com o tempo real do
  frame. Com a câmera dentro do funil, `WindVolumeEffect.interior_gain()` desenha o volume com 30%
  da densidade (`look.inside_clear`): é ajuda de visualização, não física.
- **Atmosfera (`scripts/fx/`, fase 4)**. A chuva e o granizo **não são partículas**: `Rain`
  (`scripts/fx/rain.gd`, um `RefCounted`) calcula por frame, na CPU, o movimento da gota em relação à
  câmera (vento da sonda 4 m acima da câmera + queda − velocidade da câmera) e entrega 5 `vec4`
  (`Rain.gpu` → `WindVolumeEffect.rain` → campos `rain_*` de `VolumeParams`). O desenho é em
  `volume_composite.comp`: 3 cilindros de riscos em volta da câmera, com o eixo nesse movimento,
  cortados pela profundidade da cena e somados à imagem; o granizo são 2 cilindros de traços curtos.
  Debaixo de um teto (`Main._under_roof`, um raio de física para cima a cada 4 frames) as camadas de
  perto somem.
  `Rain` também decide o "tempo": quanto chove em cada lugar, os episódios de granizo e
  o uniform global `rain_wet` (chão molhado em `ground.gdshader`). `LightningBolt` gera a malha do
  raio a cada descarga; o `main` tira dele o clarão (`WorldEnv.aim_flash`/`set_flash`, `volume.flash`)
  e agenda o trovão. Nada disso entra no vento nem no dano.
- **Cabos (`scripts/world/power_lines.gd`)**. Uma malha só para todos os vãos; a posição de cada vértice
  sai de `cable.gdshader` (catenária, balanço pelo vento da simulação, queda quando um poste cai) a
  partir de três uniforms de instância. A CPU só olha `Piece.attached` dos dois postes de cada vão.
  `Village.poles` e o sinal `Village.built` existem para isso.
- **Som (`scripts/audio/sound_manager.gd`)**. Laços (rugido grave e médio no eixo do vórtice, vento,
  assobio, chuva) com o volume em dB calculado no script, vozes posicionais para os eventos do
  `DebrisManager` (sinais `piece_released`, `piece_broken`, `piece_hit`, `glass_shattered`) com teto de
  11 eventos/s, trovão com atraso `d/340`, limitador no Master. Os `.wav` são gerados por
  `tools/gen_audio.py`.
- **Interface (`scripts/ui/`)**. `Hud`, `TuningPanel` (tecla G) e `StartMenu` ficam em camadas de canvas
  separadas: a do HUD some com `H`, a do painel e da tela inicial (`UI`, camada 2) não. A tela inicial
  troca de preset recarregando a cena com `Main.restart_args` (estático, passa por cima da linha de comando).
- **Árvores (`scripts/world/tree_builder.gd`, `assets/trees/`)**. 3 malhas por espécie (carvalho,
  álamo, conífera, arbusto) no tamanho nominal de 10 m, que o vilarejo escala. Vêm de **modelos prontos**
  (CC BY 4.0) preparados por `tools/blender/prep_tree.py` (`.glb` + `.json` por variação, texturas por
  espécie, `leaf_sprites.png`); sem eles, do gerador procedural de antes (`TreeBuilder.use_models`,
  `--tree-models=0`). Carvalho, álamo e arbusto saem do mesmo carvalho deformado; a conífera, do
  junípero. Cada malha tem os galhos principais numerados (`COLOR.a`), um sorteio por cartão de folha
  (`CUSTOM0.y`) e um LOD 1 feito pelo `TreeBuilder` (subconjunto de índices). A física da árvore não lê a
  malha (caixa do tronco + esfera da copa), mas lê o `.json`: massa e fração de folha de cada galho
  principal. Folhas que somem, galhos que viram corpo e a área da copa que cai: `Fracture` (seção
  "folhas e galhos") e `DebrisManager._shed_branches`; regras em `docs/FISICA.md` 6.7.

`docs/FISICA.md` tem as fórmulas, de onde vêm e o que os testes medem. `docs/pesquisa/` tem o
levantamento bruto (6 arquivos, com fontes e o que não foi confirmado). `docs/ROADMAP.md` tem o que falta.

## Convenções e armadilhas

1. **Blocos de parâmetros são espelhos manuais.** `SimParams` (`wind_common.glslinc`) ↔
   `WindSim._pack_params`, `VolumeParams` (`volume_common.glslinc`) ↔ `WindVolumeEffect._pack_params`.
   std140, **só `vec4`**, mesma ordem. Mudou um lado, mude o outro na mesma edição.
2. **O modelo do vórtice existe em GLSL e em GDScript.** Mudou uma fórmula em `target_wind()`, mude
   `TornadoModel.wind_at()`/`pressure_deficit()` e rode os dois testes: o `--selftest` compara os dois.
   A constante `ALOFT` (0,8837) também aparece como `0.7813` (ALOFT²) em `volume_march.comp`.
3. **Binding = posição na lista** passada a `GpuKit.make_pass()`; o binding 0 é sempre o bloco de
   parâmetros. Um compute list por passe. Cadeias começam e terminam no índice 0 de cada par de texturas.
4. **Nada de GPU fora da thread de render.** `_sim_step` empacota na thread principal
   (`WindSim.prepare_step`) e despacha com `RenderingServer.call_on_render_thread`. O raymarch lê uma
   cópia do modelo feita por `sync_model()`.
5. **Células cúbicas.** A caixa é 256×128×256 m e toda grade tem proporção 2:1:2 (o solver usa um só `h`).
6. **`vmax` não é o vento da classe EF.** A escala mede o pico em relação ao chão (giro + influxo +
   translação + subvórtices). `EF_PRESETS` guarda esse `peak` e `apply_ef()` acha o `vmax` por bisseção.
   Mexeu em `swirl`, `bl_delta`, `sub_strength` ou translação: os presets se recalibram, mas rode os testes.
7. **Peça presa não lê o vento no próprio lugar.** Dentro da caixa de obstáculo da casa a grade tem vento
   zero: a `Structure` amostra `ref_points` a 6 m das paredes. Peça recém-solta usa o piso de 60% do
   modelo pelo mesmo motivo (`DebrisManager._apply_wind`).
8. **A grade colocada não zera a divergência** (sobram ~68% por passo, com SOR ou com Jacobi e com
   qualquer número de iterações: é limite do estêncil). O critério do autoteste é ela ficar abaixo de
   5% de `vmax/R`. Trocar por grade MAC é item do roadmap, não um bug a "consertar" de passagem.
9. **Tudo é montado em código.** `scenes/main.tscn` só tem câmera, `WorldEnvironment` e `HUD`.
   Malha de caixa é um `BoxMesh` unitário compartilhado, escalado no `MeshInstance3D` (o Godot instancia).
10. **Camadas de colisão**: 1 chão e fundações (e tocos) · 2 peça presa (congelada, `FREEZE_MODE_STATIC`) ·
    4 detrito · 8 pedaço de peça quebrada (bate em 1 e 2, não nos outros detritos: ver armadilha 21).
11. **Número novo de física entra com fonte.** Coeficiente ou limiar novo: comentário com a origem
    (ou "estimativa") e, se couber, uma verificação em `tools/run_tests.gd`.
12. **GDScript não tem `%e`** em strings de formato, e `:=` não infere tipo de valor vindo de `Dictionary`
    (declare `var x: bool = d.campo`).
13. Erro de compilação de `.comp`: o fonte expandido (com `#include` resolvido e números de linha) é
    gravado em `user://shader_debug/`; o caminho aparece no erro.
14. **Aparência não consome `_rng`.** Em `village.gd`, `_rng` decide traçado, massas e ventos de falha;
    `_vis` e `_tree_vis` decidem espécie, enfeites e tons. Sorteio novo de aparência vai nos dois últimos,
    senão o vilarejo inteiro (e o resultado dos testes de dano) muda de lugar. Os sorteios da fase 3
    (vento de quebra de cada vidro, esbeltez e raiz de cada árvore) têm o seu gerador, `_fx`, e os
    enfeites da fase 5 (móveis, lixeiras, fardos) o `_prop_vis`. O carro novo consome os mesmos sete
    sorteios de `_vis` que as sete caixas do antigo: é de propósito.
15. **Um material por (shader, parâmetros)**, via `Village._shader_mat()`: nunca um por peça. O que varia
    por peça vai em uniform de instância (`piece_seed`, `piece_offset`, `slope_dir`, `leaf_tint`).
    Painéis da mesma parede dividem a semente e recebem o deslocamento (`_continue_pattern`): assim as
    ripas passam de um painel para o outro sem emenda.
16. **Uniform de instância em malha de duas superfícies precisa de `instance_index(n)` explícito.** A
    casca e a folhagem são dois shaders na mesma instância e dividem a mesma tabela; sem o índice, a
    folha recebia a cor da casca.
17. **Material novo tem de escurecer sob o funil.** Inclua `inc/vortex_common.gdshaderinc`, calcule
    `volume_shadow()` e multiplique a luz direta em `light()` (macro `BOX_LIGHT` nas caixas). Um
    `StandardMaterial3D` não recebe essa sombra: use `paint.gdshader` para cor lisa.
18. **Meça contra a base na mesma hora, alternando as duas**: neste notebook o fps varia ±10% de uma
    execução para outra. (Esta nota dizia que a primeira execução depois de editar um `.gdshader`
    engasgava ~0,45 s por variante, com `process 4xx` na linha `PERF`: eram as travadas do `present`
    da armadilha 33, que acontecem em qualquer execução na tela principal deste PC.)
19. **SSIL só no `high` e no `ultra`; SDFGI desligado** (perfis em `SimConfig.POST`, armadilha 53;
    o SDFGI custou ~20% de fps e não acompanha peças que voam). O orçamento de
    imagem do chão é o que mais pesa: ele cobre a tela, então leitura de textura que só serve de perto
    ou só no asfalto fica atrás de um `if` em `ground.gdshader`.
20. **Impacto não é o resíduo sozinho.** `Fracture.contact_dv` vale o menor entre a mudança real de
    velocidade e o que sobra dela depois de tirar vento e gravidade. Só o resíduo acusava "impacto" numa
    cerca prensada pelo vento contra uma parede (força de contato enorme, velocidade parada), e a peça
    quebrava parada. E a peça recém-solta nasce encaixada nas vizinhas ainda presas: o Jolt a expulsa com
    um tranco de ~10 m/s que não é batida, por isso os primeiros 0,5 s não contam (`RELEASE_GRACE`).
21. **Tetos da quebra.** `MAX_FRAGMENTS` (até 320 pedaços vivos; os parados mais antigos são reciclados;
    o teto real é `fragment_cap()`, a folga sob `MAX_FREE` menos 200), `BREAKS_PER_TICK` (1: a batida que
    não coube fica em `Piece.break_pending`) e o `MAX_FREE` de sempre. Os pedaços ficam na camada 8, fora
    da colisão entre detritos, são atualizados a 10 Hz, e quem dorme no chão a 5 Hz. Sem isso a física
    do EF3 ia a 9–12 ms (base: 5–7). Peça deitada e parada com vento que não
    vence o atrito tem a força zerada (zona morta em `_apply_wind`), senão nunca dorme.
22. **`print` por evento custa caro.** Com `--debug-breaks` a física "sobe" de 5 para 10 a 18 ms e aparecem
    picos de 50 a 150 ms: é o console, não o Jolt. Meça sempre sem ele.
23. **O vidro mexe na calibração da escala EF.** Com a janela quebrada (43 m/s ±10%) a casa vira `breached`
    e o telhado, calibrado para 53 m/s com a casa fechada, sai perto de 46. O dano agregado do EF2 ao EF5
    subiu com a fase 3 (tabela em `docs/FISICA.md`, seção 6.6); EF1 segue em 0%. Mexeu em `V_GLASS`,
    em `Fracture.MISSILE_*` ou na eficiência do impacto: rode os cinco EF e compare com a tabela.
24. **O critério tronco × raiz usa um diâmetro à altura do peito próprio** (`h / esbeltez`), não o
    `trunk_r` da colisão e do desenho, que é bem mais grosso. Com o raio do desenho nenhuma árvore partiria.
25. **A base da nuvem deixou de ser constante.** O valor vivo é `WindSim.u.cloud_base` (o painel mexe);
    `SimConfig.CLOUD_BASE` é só o padrão. Os três lugares que têm de concordar leem a mesma chave:
    `SimParams.ground.z` (dens_sources), `VolumeParams.box_min.w` (o `WindVolumeEffect` lê `sim.u`) e
    `TornadoModel.funnel_radius(z, cloud_base)` (quem chama passa: o HUD passa; o padrão do argumento
    continua sendo a constante, que é o que os testes usam).
26. **O painel não mexe em `vmax` direto.** Ele mexe em `Main.peak_target` e chama `Main.recalibrate()`
    (a bisseção de `calibrate_peak`, 6 a 23 mil chamadas de `wind_at`: 20 a 100 ms), com 0,12 s de atraso
    depois do último movimento do slider. Parâmetro novo do modelo que muda o pico: passe por `_set_model`.
27. **Controle de interface não pega foco** (`focus_mode = FOCUS_NONE` em slider e botão): as teclas têm
    de continuar chegando ao `_unhandled_input` do `main`. E `set_anchors_preset()` sozinho não
    redimensiona um controle criado em código: use `set_anchors_and_offsets_preset()`.
28. **Toda saída passa por `Main._quit()`**, que para os sons e espera 10 frames. Sair com um laço
    tocando deixa "resources still in use at exit" (a limpeza do servidor de áudio é por frame do laço
    principal, não por tempo). Não chame `get_tree().quit()` direto.
29. **Evento de som não toca na hora**: entra numa fila e passa por um teto de 11 por segundo, com
    prioridade para o que se solta e quebra sobre a pancada comum. Com o tornado em cima do vilarejo o
    `DebrisManager` emite centenas de `piece_hit` por segundo; tocar todos custava as 12 vozes o tempo
    todo e virava chiado.
30. **Os laços de áudio são periódicos por construção** (ruído montado no domínio da frequência em
    `gen_audio.py`): não ponha fade nem crossfade neles. O laço vem do `.wav.import`
    (`edit/loop_mode=2`, `compress/mode=0`); reimportar com os padrões tira o laço do arquivo (o
    `SoundManager` o religa em código, mas com QOA).
31. **A chuva é desenhada na composição, depois do raymarch** (`volume_composite.comp`): fica por cima
    do funil e some atrás da geometria pela profundidade da cena, mas não é atenuada pelo volume que
    está entre a câmera e o risco (os cilindros ficam a 3, 8,5 e 26 m). Sem o `Compositor`
    (`--no-volume`) não há chuva desenhada; o chão molhado e o som continuam. O raio é opaco e escreve
    profundidade de propósito.
32. **A chuva usa um vento só por frame** (o do ponto da câmera): os riscos têm todos a mesma direção,
    com ponto de fuga no eixo do movimento, e a 0,12–0,4 rad dele a chuva some (o cilindro foge para o
    infinito). A base em volta do eixo é levada de um frame para o outro (`Rain._e1`, transporte
    paralelo): recalcular por produto vetorial com um eixo fixo faz o desenho pular quando o vento
    vira. A fase (`rain_axis.w`) é acumulada na CPU com o tempo real × escala de tempo, não com os
    passos da simulação (0, 1 ou 2 por frame: a chuva tremeria a 60 Hz).
33. **Os "engasgos de ~140 ms" eram travadas de ~500 ms do `present`, e não são do projeto.** Na tela
    principal deste notebook (o painel de 240 Hz) a janela do Godot trava ~0,5 s de vez em quando,
    sobretudo nos primeiros 10 s: acontece igual num projeto vazio (0 a 12 travadas em 12 s) e não
    acontece nas outras telas. O `delta` do `_process` é cortado em 8 passos de física (~133 ms), por isso
    pareciam "140 ms"; meça engasgo com `Time.get_ticks_usec()` (é o que a linha `ENGASGO` faz).
    **Toda medição neste PC leva `--screen 0`** (argumento do Godot, antes do `--`). Com isso o maior
    frame de 36 s de EF3 ou de EF5 no `high` fica em 27–32 ms (152 e 135 fps de mediana; antes da fase 5,
    99 e 76). Um frame isolado de 40 a 58 ms ainda aparece a cada 4 ou 5 execuções, sem causa identificada.
34. **SOR da pressão: não mexa em varreduras e `sor_omega` separadamente.** O laço "a pressão de um passo
    é o chute do seguinte" explode quando `(omega - 1)^varreduras` passa de ~0,35 (medido: 2 varreduras
    com 1,7 e 6 com 1,85 divergem; o vento vai ao teto de 160 m/s). O padrão é 8 varreduras com 1,6
    (fator 0,017). Cada meia varredura despacha só a metade da grade em x (`wind_sor.comp` acha a célula
    pela paridade) e lê e grava a mesma textura como imagem: não a ligue também como sampler no mesmo passe.
35. **Monitores de física do Godot com o Jolt**: `TIME_PHYSICS_PROCESS` é o maior tick do último
    segundo (não a média) e `PHYSICS_3D_ACTIVE_OBJECTS`, pares e ilhas dão zero. O tick inteiro é
    sincronização dos corpos com a cena + scripts + passo do Jolt; o `--profile` mede o script
    (`WORLD`), o passo do Jolt e a diferença entre frame com e sem tick (`DESENHO`). No EF5 o script do
    `DebrisManager` são ~2,5 ms (11,5 µs por peça atualizada, dos quais 1,5 da sonda e 2,3 do piso de
    60% do modelo) e o Jolt menos de 1 ms.
36. **`DebrisManager.free` é um `Array`** e esconde `Object.free()`: para liberar o nó use `queue_free()`.
37. **Exportação**: os `.comp` e `.glslinc` são lidos como texto por `GpuKit` e só entram no pacote pelo
    `include_filter="*.comp, *.glslinc"` do preset; `logs/`, `shots/`, `docs/`, `tools/` e `build/` ficam
    de fora pelo `exclude_filter` (em `logs/` há `.wav` de depuração com `.import`, que iriam junto).
    Kernel novo entra sozinho; extensão nova de arquivo lido como texto precisa entrar no filtro.
38. **Enfeite repartido na quebra** (`Fracture.split_decor`): só o enfeite em cubo unitário e sem rotação
    é cortado em fatias; o resto vai inteiro para o pedaço mais próximo. A fatia de janela ou porta
    precisa de `piece_offset` e `piece_whole` (uniforms de instância de `opening.gdshader`) para o
    desenho continuar de uma fatia para a outra. Enfeite novo com shader que desenha pelo tamanho da
    caixa (`v_half`) precisa do mesmo tratamento.
39. **O carro é uma malha em metros** (`CarBuilder`, 5 superfícies, origem no centro da caixa de colisão)
    com `paint.gdshader` por superfície; a física continua sendo a caixa de 4,4 × 1,25 × 1,8 m. O
    `paint` aceita malha que não é cubo porque `BOX_VERTEX` trabalha em metros com escala 1.
41. **A câmera não é mais orbital: não existe `camera._goal_target` nem distância mínima.** Para mover
    a câmera por código use `place()` (na hora), `fly_to()` (suave) ou escreva em `pos`/`yaw`/`pitch`
    antes do `update()`. `camera.target` é só leitura (ponto olhado: pivô da órbita e mira do clarão).
    A entrada de mouse fica em `_unhandled_input` (o painel `G` e a tela inicial recebem o clique
    antes), mas soltar o botão direito é tratado em `_input` e conferido no `update()`: sem isso o
    mouse ficava capturado se o botão fosse solto em cima de um painel. `Vector3` é float de 32 bits:
    compare com `FreeCamera.MIN_HEIGHT` por tolerância, não por igualdade.
42. **Carona no tornado e teletransporte**: quando o tornado sai de cena e nasce outro
    (`_respawn_storm`), `anchor` pula centenas de metros; `FreeCamera` trata salto maior que
    `CARRY_JUMP` (8 m num frame) como teletransporte e vai voando em 3 s. `place()` zera a referência
    da carona: chame-o depois de reposicionar a tempestade, não antes.
40. **O clarão do relâmpago no volume tem direção** (`VolumeParams.flash_dir`, `flash_light()` em
    `volume_common.glslinc`). O termo antigo, um branco uniforme somado em todo o volume, estourava o
    funil: não volte a somar `flash` sem o fator de face e de oclusão.
43. **A forma do condensado mora em `inc/cloud_shape.glslinc` e é parametrizada por macros `CS_*`** que
    quem inclui define antes (`dens_sources.comp` a partir de `SimParams`, `volume_march.comp` a partir
    de `VolumeParams`). Mexeu na superfície do funil (`cs_funnel`, `cs_head`), mexa em
    `TornadoModel.funnel_radius()`; mexeu em `cs_equilibrium()` ou `cs_hollow()`, os dois shaders mudam
    juntos (é o que mantém a perturbação do solver centrada em zero). `K_COND` (0,17 1/m) continua
    duplicado em `wind_common.glslinc` e `volume_common.glslinc`.
44. **`inside_clear` ficou desligado (padrão 1,0).** Era a muleta de desenhar o volume com 30% da
    densidade com a câmera dentro do funil. Agora o funil é um tubo: `cs_hollow()` tira 95% do condensado
    no eixo (chave `hollow` de `WindSim.u`, vale para o solver e para o raymarch) e `dens_sources.comp`
    tira a poeira do núcleo; o raymarch usa o oco ao quadrado (0,25% no eixo; com 5% a visada pelo tubo
    virava névoa). `WindVolumeEffect.interior_gain()` continua existindo (o teste usa) e
    devolve 1 com o padrão.
45. **A névoa de distância é a do volume, não a do `Environment`** (`fog_enabled = false` em
    `world_env.gd`; só religa com `--no-volume`). `atmosphere()` roda na composição com a profundidade
    cheia. As cores do horizonte estão em três lugares que têm de concordar: `WorldEnv.FOG_COLOR` e
    `HORIZON_GAIN` (céu, `storm_sky.gdshader`), `WindVolumeEffect.fog_color` / `horizon_color` (névoa) e
    os padrões dos uniforms do shader de céu. Material transparente novo não recebe névoa própria: é
    enevoado junto com o que está atrás dele.
46. **A tempestade tem lado.** A borda da nuvem (`cs_slot`), a fenda clara, a cauda e a cortina de chuva
    são posicionadas em relação a `SimConfig.SUN_DIR` e ao centro do vórtice: o sol baixo entra por baixo
    da base pelo lado aberto. Girar o sol gira a tempestade. A sombra da camada de nuvem **não** chega à
    cena (o `DirectionalLight3D` não sabe dela); com o sol a 19° o vilarejo fica mesmo em luz.
47. **Ruído Worley no deslocamento de superfície: o sinal importa.** A textura vale 1 no centro da
    célula. A nuvem tem de estufar no centro e afundar na borda (`0.5 - n`): com o sinal trocado as bordas
    das células viram cristas finas e a base fica com "veias". E a oclusão do ambiente usa a
    profundidade em relação à forma lisa (`erosion + d_e`): sem isso os vincos acendem em vez de escurecer.
48. **O raymarch só anda em cinco trechos** (caixa, cilindro do funil, cilindro da nuvem-parede, laje
    da nuvem cortada na borda da tempestade e, desde dez/2026, o cilindro baixo da nuvem de detritos),
    calculados em `main()` de `volume_march.comp`. Forma nova que saia desses trechos é cortada com borda
    reta: aumente o trecho junto. A câmera `top` desceu para 95 m (a 330 m ficava dentro da nuvem, que
    agora é opaca).
49. **A nuvem de detritos é analítica** (`debris_sigma()` em `volume_march.comp`: saia de EF2 em diante,
    bainha no EF5, coluna de poeira tênue debaixo do funil pendente do EF0–EF2), com a força tirada do
    `vmax` e o grão levado pelo giro do modelo. A poeira do solver continua (rastro, casas, sombra na
    cena), mas com `u.dust_base` de 1,5 para 0,5: com os dois cheios a base virava um tambor marrom
    opaco. O ganho é `look.debris` (vai em `VolumeParams.look.y`, que era "livre").
50. **Razões de luz do funil se medem juntas.** A luz de preenchimento (`FILL_GAIN`, `FILL_POW`) clareia o
    lado de sombra com luz lateral, mas qualquer termo que chegue à face oposta ao sol clareia também o
    centro da silhueta em contraluz, e a meta frente:contraluz ≥ 8 é apertada (8,4 medido). Por isso o
    termo angular `(1 + n·sol)^2,5` e o corte do lado iluminado. Mexeu em luz do condensado: refaça as
    vistas `frente`, `contra` e `lado` (protocolo em `docs/DESEMPENHO.md`, seção 10) e confira as razões.
51. **Ruído novo na base tem de ter média igual à de antes.** O relevo e a oclusão da base foram
    calibrados com a média dos canais de `cloud_tex` (0,62 no Perlin-Worley); um termo somado com média
    errada clareia ou escurece a base inteira (aconteceu: +30%). Misture leituras do mesmo canal
    (`mix`) ou use a diferença de duas leituras (`macro` em `cs_deck_noise`), que têm média conhecida.
52. **O ruído do chão é uma textura 3D sem mipmaps** (`wind_noise`, 64³). Camada cujo texel fica menor
    que o pixel vira serrilhado (de perto, arcos em volta da câmera; de longe e do alto, um padrão de
    grade). `ground.gdshader` mede o tamanho do pixel no chão por `dFdx`/`dFdy` (fora de qualquer `if`) e
    leva cada camada para a média antes disso. Camada nova no chão: faça o mesmo.
53. **Pós-processamento por preset** (`SimConfig.POST` sobre `POST_BASE`, aplicado por
    `WorldEnv.apply_post`). A qualidade do SSAO e do SSIL e o filtro da sombra são globais do
    `RenderingServer`, não do `Environment`. O governador não liga nada: `WorldEnv.limit_post` só tira do
    perfil (os testes conferem). `--post=antes` é o perfil de todos os presets até dez/2026.
    **TAA não serve aqui**: ele roda depois do `CompositorEffect` e trata como ruído a chuva desenhada na
    composição (os riscos somem). O `ultra` não tem folga: no EF5 ele já ficava em ~50 fps antes.
54. **Modelos de árvore: rode o Blender, não edite o `.glb`.** `blender --background --factory-startup
    --python tools/blender/prep_tree.py [-- oak_0 ...]` refaz tudo de `art_source/trees/` (fora do git;
    tem um `.gdignore` local para o Godot não importar os originais de 4096²) e grava os `.import`
    (sem LOD automático, sem compressão de malha, texturas VRAM com mipmaps). Depois:
    `godot --path . --headless --import`. Deformações e galhos retirados de cada variação ficam em
    `VARIANTS` no script. O exportador glTF grava `v' = 1 - v`: os canais próprios (UV2, UV3) são
    desvirados no script, o UV do modelo não.
55. **Canais da malha da árvore modelo** (os mesmos do procedural para o balanço): `UV2` = (altura/H,
    w1), `COLOR` = (fase 1, w2, fase 2, galho principal / 16), `CUSTOM0` (`TEXCOORD_2`, RG float) =
    folha: (profundidade na copa, sorteio do cartão) · casca: (1 = some no LOD 1, 0). O cartão copia os
    canais do ponto de casca que o sustenta (por isso não descola); o galho de 2º nível parte do w1/w2
    do pai na junta. `COLOR` chega em 8 bits: o número do galho é `round(a × 16)`. `add_surface_from_arrays`
    com `CUSTOM0` precisa da flag `ARRAY_CUSTOM_RG_FLOAT << ARRAY_FORMAT_CUSTOM0_SHIFT` (sem ela o Godot
    espera bytes e a superfície não nasce).
56. **Uniforms de instância da árvore**: 0 `bark_tint`, 1 `leaf_tint`, 2 `leaf_size`, 3 `trunk_cut`,
    4 `limbs_gone` (bits, float), 5 `leaf_loss`. O que some (galho, cartão) vai para a origem no
    `vertex()`: triângulo degenerado, sem fragmento nem sombra. O corte do tronco continua um `discard`.
    Cor de referência do shader (`bark_ref`, `leaf_mean`) é **linear**: a cor de instância chega
    linear, e um `vec3` passado por `set_shader_parameter` não é convertido mesmo com `source_color`.
57. **A área da árvore presa muda com o vento.** `Structure.evaluate` põe em `p.area` a área da copa
    daquele vento (`Fracture.tree_area_at`), e a resistência foi calibrada com a área do `v_fail`
    (`Fracture.setup_tree_loss`, em `Village._tree`). Mexeu em `LEAF_DRAG_SHARE`, na curva da desfolha
    ou nos galhos: confira que a carga `V²·fator` ainda cresce com o vento (há teste) e o dano agregado.
    Os sorteios de folha e galho usam um gerador próprio semeado pela posição (armadilha 14).
58. **Tabelas dos detritos leves são espelhos manuais** (como os blocos de parâmetros): `DebrisSprites.CELLS`
    e `POOL` ↔ `CELL_SHAPE` e `POOL` em `debris.gdshader` ↔ `CELL_LOOK` em `debris_draw.gdshader` ↔
    `CELLS` em `tools/gen_debris_atlas.py`. O teste confere os quatro (lê os shaders e o script como
    texto). A ordem das células é a do atlas: mudou uma, regere o atlas, reimporte e rode os testes.
    Alpha da cor do evento = `(cat + 0,5) / 16`; da partícula = `(célula + 0,5) / 64 (+ 0,5 se cai como
    folha)`. O tau de folha (0,12–0,2 s) é só das categorias folha e agulha **dos eventos**: a folha da
    poeira cai como terra (era assim antes, e mudar isso mudaria a física das partículas).
59. **Partícula no chão não usa o estado do voo.** A posição física continua presa a 4 cm e o vento rasteiro
    pode arrastá-la; quem deita, encosta e retarda a vida é a orientação e o desenho. Evento novo pode
    reaproveitar partícula pousada (a faixa de índices é um anel); poeira pousada só dá lugar a uma nova
    a 0,08 tentativa/s. Tamanho mínimo na tela (`MIN_PX` = 1,8 px, até 6×) em `debris_draw.gdshader`:
    sem ele o detrito de 5 cm some de longe e a nuvem de detritos fica rala.
60. **Caminho com espaço sem aspas quebra o Godot de console.** `D:\Godot Global\...` sem aspas numa linha
    de comando cria um arquivo `D:\Godot`, e daí o `Godot_v4.8-beta3_win64_console.exe` falha com
    `CreateProcess failed, error 193`. Ponha sempre aspas nos caminhos (`--shot="D:/Godot Global/..."`);
    se o erro aparecer, procure `/d/Godot` e mova-o para fora.
61. **O desenho da casa em camadas depende de uniforms de instância que a quebra tem de levar.** A
    parede guarda a janela ou a porta em `wall_opening` (coordenadas da parede: u desde a ponta da
    parede, altura do piso), e `Fracture.shatter` a copia para cada tábua; a janela ganha `detached = 1`
    em `Piece.release` e nas fatias de `split_decor` (sem isso o painel que voa mostraria um quarto atrás
    do vidro). Os montantes ficam no lugar certo porque `u = v_local.x + piece_offset.x`: painel novo de
    parede precisa de `_continue_pattern`, senão os montantes recomeçam no meio dele.
62. **Lado de fora das placas do galpão desmontado** (`siding`, `mode` 1): a placa é a de espessura menor
    que 10 cm e o lado de fora é o do sinal de `piece_offset` no eixo da espessura (o `pos` de
    `Fracture.plan_shell` em relação ao centro do galpão). O galpão inteiro tem `piece_offset` zero.
    Mudou o plano de casca, confira o sinal.
63. **A empena é um `PrismMesh` em metros, não um cubo escalado**: `v_half` vale 0,5 nela. Por isso a
    espessura da parede vem do uniform `thick` e a empena não usa `contact_ao` (que precisa da altura).
