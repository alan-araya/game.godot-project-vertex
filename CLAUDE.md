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
- **Rodar**: `godot --path .` · tornado EF3 atravessando o vilarejo, preset `high`.
- **Testes sem GPU** (modelo do vórtice, cargas de vento, falha progressiva, regras de quebra; 85 verificações):
  `godot --headless --path . --script tools/run_tests.gd` · sai com código 0 se passou.
  Não há como rodar um teste só: comente as chamadas em `_run()`.
- **Autoteste da GPU** (solver contra o modelo analítico, tornado parado, sem vilarejo):
  `godot --path . -- --q=medium --selftest` · imprime `SELFTEST PASSOU/FALHOU`, código de saída 0/1.
- **Screenshot**: `-- --ef=3 --shot=<png absoluto> --shot-after=20 --quit-after-shot`
  Série numa execução: `--shot=<base.png> --shot-times=14,20,26 --quit-after-shot` grava `<base>_<t>.png`.
  O tornado nasce em x = -230 e leva ~14 s para chegar às primeiras casas.
- **Medir**: `-- --profile=4 --quit-after=30 > logs/x.log 2>&1` imprime a cada 4 s fps, passos/s, tempo
  de GPU entre as marcas `wind:*` e a linha `WORLD` (peças soltas, no ar, dano, vento). `--diag` soma a
  divergência antes/depois da projeção (leitura síncrona: trava o frame, só para medir).
  `--debug-debris` imprime a peça com a maior força/peso. Mande para arquivo e leia o arquivo.
  A linha `PERF` traz `physics` (o último frame) e `physics méd/pico` (o intervalo); a `WORLD` traz
  quebras, pedaços vivos, impactos de míssil, vidros, árvores partidas e o custo do script do
  `DebrisManager` por tick.
- **Destruição fina**: `--debug-breaks` imprime cada quebra, míssil, vidro e árvore partida com a posição
  (serve para apontar a câmera; **não meça desempenho com ele**, ver armadilha 22). `--no-breaks` e
  `--no-missiles` desligam a quebra por impacto e o míssil de vento, para comparar.
- Cena: `--ef=0..5`, `--hurricane=0..5`, `--still --at=x,z`, `--start=x,z --heading=graus`, `--detail=1|2`,
  `--seed=N`, `--cam=wide|street|chase|top|cinema|close|trees`, `--cam-at=x,y,z --cam-to=x,y,z` (câmera
  livre para conferir um detalhe), `--no-village`, `--no-volume`, `--no-particles`, `--time-scale=0.25`, `--hud=0`.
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
  confinamento → divergência → Jacobi → projeção, grade colocada) não gera o tornado sozinho: ele
  **relaxa para o alvo** (`wind_forces.comp`, "nudging") e acrescenta o que o modelo não tem
  (obstáculos, turbulência, advecção). Longe do eixo o relaxamento é fraco e o solver manda.
- **Funil visível = física, não arte**. Condensa onde `déficit de pressão ≥ ρ·g·(z_base − z)`. Essa
  condição aparece em três lugares que têm de concordar: `dens_sources.comp` (dentro da caixa),
  `funnel_density()` em `volume_march.comp` (acima da caixa, analítico) e `TornadoModel.funnel_radius()`.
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
- **Desenho**. `WindVolumeEffect` é um `CompositorEffect` pós-transparente: raymarch em três trechos
  (caixa da simulação, funil analítico acima dela, camada de nuvem) → filtro temporal → composição no
  buffer HDR. Partículas (`debris.gdshader`) e materiais (`ground`, `tree`, `bark`) amostram `wind_vel`.
- **Materiais da cena (`shaders/spatial/`)**. Tudo procedural, sem textura em disco: `siding` (ripas),
  `shingles` (telha), `masonry` (concreto e tijolo), `wood` (cerca, poste, caixote), `opening` (janela e
  porta numa caixa só), `paint` (cor lisa), `ground`, `tree` + `bark`. Todos incluem
  `inc/vortex_common.gdshaderinc` (os uniforms globais e `volume_shadow()`); os de caixa incluem
  `inc/box_common.gdshaderinc`, que desenha o padrão **em metros no espaço do objeto** (acompanha a peça
  que voa). O céu é `shaders/sky/storm_sky.gdshader`.
- **Sombra do volume na cena**. `main.gd` expõe `WindSim.shadow_tex` como o uniform global `wind_shadow`
  (r = sol, g = céu). `volume_shadow()` encadeia três leituras de 110 m ao longo do raio do sol e os
  shaders multiplicam a luz direta por ela na função `light()`.
- **Árvores**. `TreeBuilder` gera 3 malhas por espécie (carvalho, álamo, conífera, arbusto) no tamanho
  nominal de 10 m e o vilarejo as escala. A física não lê a malha: continua caixa do tronco + esfera da copa.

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
8. **A grade colocada com Jacobi não zera a divergência** (sobra ~55%). O critério do autoteste é ela
   ficar abaixo de 5% de `vmax/R`. Trocar por grade MAC é item do roadmap, não um bug a "consertar" de passagem.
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
    (vento de quebra de cada vidro, esbeltez e raiz de cada árvore) têm o seu gerador, `_fx`.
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
18. **Depois de editar um `.gdshader`, a primeira execução engasga** (~0,45 s por variante, compilando
    pipelines; a linha `PERF` mostra `process 4xx`). Descarte essa execução ao medir fps. E meça contra a
    base na mesma hora, alternando as duas: neste notebook o fps varia ±10% de uma execução para outra.
19. **SSIL e SDFGI estão desligados de propósito** (custam ~12% e ~25% no `high`). O orçamento de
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
