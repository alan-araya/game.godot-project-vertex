# Desempenho

Medições da fase 5 (01/12/2026): linha de base, causa dos engasgos, o que foi tentado, o que ficou e o
que foi revertido. Máquina: notebook com RTX 4060 Laptop (8 GB), janela de 1600×900, Godot 4.8-beta3,
Vulkan / Forward+. Cena: tornado EF3 ou EF5 atravessando o vilarejo padrão (semente 7: 13 casas, 770
peças em 101 estruturas), ou furacão de categoria 5.

**Meta do MVP**: no preset `high`, com o EF3 e com o EF5 sobre o vilarejo, frame de no máximo 16,6 ms
(60 fps) no pior intervalo de 4 s, nenhum engasgo acima de ~50 ms depois dos primeiros segundos e a
simulação a 60 passos/s. **Resultado: atingida** (seção 6).

## 1. Como medir

```powershell
& "D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe" --path . --screen 0 -- --q=high --ef=3 --profile=4 --quit-after=36 > logs/x.log 2>&1
```

A cada 4 s saem as linhas:

- `PERF`: `fps` (o último meio segundo), `fps int` (o intervalo inteiro), `p99` e `pior frame` (pelo
  relógio de verdade), `engasgos` (frames acima de 40 ms), o tempo de GPU entre as marcas `wind:*` do
  último frame, `physics` e `physics méd/pico` e o tempo de render do viewport medido pelo Godot.
- `DESENHO`: chamadas de desenho, primitivas, objetos, o passo do Jolt e o tempo médio do frame com e
  sem tick de física.
- `WORLD`: o estado do vilarejo e o custo do script do `DebrisManager` por tick, por parte.
- `ENGASGO`: uma por frame acima de 40 ms, com o que aconteceu desde o frame anterior.

Três cuidados, todos aprendidos nesta fase:

1. **`--q` sempre.** Sem ele o preset é escolhido pela GPU e o governador de qualidade fica ligado.
2. **`--screen 0` neste PC.** Na tela principal o `present` trava (seção 3).
3. **`physics` é o maior tick do último segundo**, não a média (é assim que o Godot preenche o monitor),
   e o `delta` do `_process` é cortado em ~133 ms: engasgo só se mede com `Time.get_ticks_usec()`.

O fps varia ±10% de uma execução para outra neste notebook. As comparações de antes e depois abaixo
alternam as duas versões (a de antes é uma cópia do commit `de0ee23`) e dão a mediana de 3 execuções.
"fps" é a mediana dos intervalos de 4 s entre 10 e 34 s; "pior" é o intervalo mais lento.

## 2. Linha de base (antes)

Medida antes de qualquer mudança, na tela principal (por isso o "pior frame" de ~147 ms: é o `delta`
cortado de uma travada de 500 ms). fps: mediana / pior intervalo.

| Preset | Grade | EF3 | EF5 | Furacão 5 | GPU por passo: velocidade + densidade | Física (maior tick por segundo): EF3 / EF5 |
|---|---|---|---|---|---|---|
| `low` | 96×48×96 | 297 / 179 | 283 / 149 | 312 / 276 | 0,6 + <0,3 ms | 4,6 / 6,7 ms |
| `medium` | 128×64×128 | 250 / 240 | 228 / 219 | 280 / 237 | 1,6 + 0,6 ms | 5,7 / 6,9 ms |
| `high` | 192×96×192 | 83 / 77 | 77 / 71 | 84 / 81 | 8,1 + 1,9 ms | 7,3 / 8,6 ms |
| `ultra` | 224×112×224 | 46 / 42 | 34 / 30 | 54 / 52 | 10,8 + 1,7 a 2,5 ms | 6,2 / 9,7 ms |

No `high` (três execuções de EF3 e três de EF5): raymarch 1,6 a 1,9 ms, composição 0,4 ms, render do
viewport 3,2 a 3,6 ms de GPU e ~1,0 ms de CPU, script do `DebrisManager` até 2,8 ms por tick (pico de
6,5), simulação sempre entre 58,7 e 61 passos/s. O `ultra` não chegava a 60 fps.

Por etapa da velocidade no `high` (com `--marks`): advecção 0,2 · forças 0,4 a 0,5 · vorticidade e
confinamento 0,6 · divergência 0,3 · **pressão (31 passes de Jacobi) 6,0** · projeção 0,3 ms.

## 3. Engasgos

**Causa: o `present` trava ~500 ms na tela principal deste notebook. Não é do projeto.**

Os "engasgos de ~140 ms" das fases anteriores e o "de 0,45 a 0,5 s na partida" são a mesma coisa: o
`delta` do Godot é cortado em 8 passos de física (~133 ms) e mostrava 140 a 150 ms; pelo relógio de
verdade cada um dura de 465 a 520 ms. Vinham de 8 a 12 nos primeiros 6 s de simulação e mais um ou
dois soltos depois (por volta dos 21 s em 7 de 10 execuções, e também aos 16, 27, 32 ou 36 s).

Como foi achado, na ordem:

| Teste (9 a 12 s por execução) | Travadas de ~500 ms |
|---|---|
| Projeto inteiro | 8 a 12 |
| Sem vilarejo · sem partículas · sem raymarch · sem som · sem chuva · sem a leitura da sonda | 11 · 12 · 11 · 12 · 12 · 7 |
| Só céu e chão, sem dar passos de simulação, preset `low` | 10 |
| V-Sync desligado · ligado · tela cheia · cache de pipelines desligado · sem relâmpago · sem HUD | 8 · 11 · 14 · 12 · 11 · 11 |
| **Projeto vazio** (uma câmera e um script que mede o frame), 13 execuções | de 0 a 11, mediana 7 |
| Projeto vazio em Direct3D 12 | todo frame leva ~260 ms |
| Projeto vazio com `--screen 0` ou `--screen 1`, 4 execuções | 0 (e 39 mil frames em vez de 18 a 24 mil) |
| Projeto inteiro com `--screen 0`: EF3, EF5 e furacão, 36 s cada | 0 |

Em nenhuma travada o script, a física ou a compilação de pipelines (monitores
`PIPELINE_COMPILATIONS_*`) apareceu: o tempo some dentro do `present`. O notebook tem três telas: duas
de 2880×1620 a 60 Hz e a principal, de 2560×1600 a **240 Hz** (o painel interno), que é onde o Godot
abre a janela e onde trava. A causa exata (driver, Optimus, composição do Windows com telas de taxas
diferentes) não foi investigada além disso: é do sistema, e a saída é abrir em outra tela.

**O que sobra de engasgo do projeto**, medido na tela 0: no EF3 e no EF5 do `high`, nenhum frame acima
de 32 ms depois da partida (seis execuções de 36 s). Em 36 s de EF5 há uma dúzia de frames entre 19 e
30 ms (0,4% deles), sempre com um tick de física dentro, sem evento que os explique. No conjunto das 17
execuções finais (todos os presets e cenários) apareceram quatro frames de 40 a 58 ms, também sem causa
à vista na linha `ENGASGO` (seção 6). A partida tem um frame de ~370 ms (montar o vilarejo e os
primeiros pipelines), antes de a tempestade começar.

Por isso **não foi feito** pré-aquecimento de materiais, pool de corpos nem espalhamento de trabalho
por frames: não havia engasgo do projeto para eles corrigirem. As hipóteses do enunciado foram
conferidas e descartadas por medição: pipeline novo (contadores em zero), criação de malhas e de corpos
na quebra (script do tick com pico de 5 ms), `queue_free` em lote (limpeza com pico de 1 ms), leitura
síncrona (só existe no `--diag`) e reconstrução do mapa de obstáculos (anotada na linha `ENGASGO`,
nunca coincidiu).

## 4. O que foi tentado

### 4.1 Pressão: SOR vermelho-preto no lugar do Jacobi · ficou

O Jacobi fazia 31 passes sobre os 3,5 milhões de células, alternando entre duas texturas. O SOR
(`wind_sor.comp`) grava no lugar, e cada meia varredura despacha só as células de uma cor (metade da
grade), então uma varredura inteira custa o mesmo que uma iteração de Jacobi e converge como várias.
Critério de aceitação: `--selftest` passando com erro de perfil não maior que o do Jacobi e divergência
depois da projeção não pior. Autoteste no `high`:

| Solver | Erro do perfil | Divergência depois (1/s) | Estável |
|---|---|---|---|
| Jacobi, 10 iterações | 8,7% | 0,0640 | sim |
| **Jacobi, 30 iterações (antes)** | **6,9%** | **0,0472** | sim |
| Jacobi, 80 iterações | 6,1% | 0,0433 | sim (25 fps) |
| SOR $\omega$ = 1,0 (Gauss-Seidel), 6 varreduras | 8,7% | 0,0619 | sim |
| SOR 1,5 · 2 / 3 / 6 / 8 varreduras | 8,7 / 8,1 / 6,7 / 6,2% | 0,0624 / 0,0538 / 0,0464 / 0,0449 | sim |
| **SOR 1,6 · 8 varreduras (escolhido)** | **5,8%** | **0,0440** | sim |
| SOR 1,7 · 2 varreduras | 34% | 38 | **não: explode** |
| SOR 1,7 · 3 / 4 / 6 / 8 / 16 / 40 varreduras | 6,7 / 6,3 / 5,8 / 5,7 / 5,3 / 5,1% | 0,0468 … 0,0429 | sim |
| SOR 1,8 · 8 varreduras | 5,5% | 0,0431 | sim |
| SOR 1,85 · 6 varreduras | 58% | 28 | **não: explode** |
| SOR 1,85 · 10 varreduras | 5,2% | 0,0430 | sim |

- **Limite de estabilidade.** A pressão de um passo é o chute do seguinte; com sobre-relaxação alta e
  poucas varreduras esse laço realimenta o erro e o vento vai ao teto de 160 m/s. Pelos casos acima, a
  fronteira fica em $(\omega - 1)^{n} \approx 0{,}35$ (0,49 e 0,38 explodem; 0,34, 0,25 e 0,20 não). O
  escolhido, 1,6 com 8 varreduras, tem 0,017: folga de 20 vezes.
- **A divergência residual não é das iterações.** Sobram 68 a 69% da divergência de cada passo com
  Jacobi-30, com SOR-8 e com SOR-40: é o estêncil da grade colocada. Só a grade MAC muda isso (roadmap).
- **Custo no `high`**: pressão de 6,0 para 1,4 ms (6 varreduras: 1,1 ms); o passo de velocidade inteiro
  de 8,0 para 3,4 ms; uma textura de pressão a menos (14 MB).
- Nos quatro presets o autoteste passa: erro de perfil de 5,9% (`low`), 5,5% (`medium`), 5,8% (`high`) e
  6,2% (`ultra`).

**Não tentados**: multigrid de dois níveis e projeção só perto do vórtice. Com a pressão em 1,4 ms o
ganho possível (menos de 1 ms) não paga a complexidade; e pular a projeção longe do eixo mexeria nas
esteiras das casas, que é justamente o que o solver acrescenta ao modelo.

### 4.2 Desenho · medido, nada cortado

Tempo de render do viewport no `high` com o EF3 (cena + raymarch + composição; base 3,14 ms):

| Mudança | Render (GPU) | Ganho | Decisão |
|---|---|---|---|
| Sem sombras do sol | 2,96 ms | 0,18 ms | fica com sombra |
| 2 cascatas em vez de 4 · sombras até 200 m · atlas de 2048 | 3,15 · 3,14 · 3,13 ms | nenhum | fica como estava |
| Sem oclusão de ambiente (SSAO) | 2,89 ms | 0,25 ms | fica |
| Sem glow | 2,92 ms | 0,22 ms | fica |
| Sem partículas (poeira, lascas, chuva) | 2,92 ms | 0,22 ms | ficam |
| Sem chuva | 3,12 ms | nenhum | fica |

A cena inteira, com as quatro cascatas, custa ~1,1 ms; o resto do render é o raymarch (1,5 a 1,9 ms) e
a composição (0,4 ms). **As peças são instanciadas**: 4,2 a 4,9 mil objetos saem em 530 a 640 chamadas
de desenho (300 a 510 mil primitivas). Não havia o que reduzir sem perder imagem; essas mesmas opções
viraram os degraus do governador (seção 5), para a máquina que precisar.

### 4.3 Física · medida, não cortada

O que o tick de física custa no pico do EF5 (700 a 800 peças soltas, 40 a 100 dormindo):

| Parte | Custo por tick |
|---|---|
| Script do `DebrisManager`: forças nas peças soltas | 2,2 a 2,6 ms (170 a 226 atualizações, 11,5 µs cada) |
| Script: avaliação das estruturas | 0,05 a 0,27 ms |
| Script: limpeza (a cada 30 ticks) | 0,02 ms na média, pico de 1,0 |
| Passo do Jolt | 0,6 a 0,9 ms (pico de 2,3) |
| Sincronização dos corpos com a cena e o resto | ~1 a 1,5 ms (por diferença) |
| **Tick inteiro, na média** | **~4,5 ms** (frame com tick 7,4 ms contra 2,9 ms sem, no `low`) |
| Monitor do Godot (maior tick do segundo) | 5 a 6 ms no `low`, 7 a 8,5 ms no `high` |

Dos 11,5 µs de cada atualização, 1,5 são a leitura trilinear da sonda e 2,3 o piso de 60% do modelo
analítico (1,1 no EF3, sem subvórtices); o resto são as leituras e escritas no corpo rígido e a conta
das três faces. O Jolt é a menor parte: dormir mais cedo, trocar formas ou camadas não mudaria o total.

O que daria ganho mudaria o resultado (atualizar as forças a 10 Hz em vez de 20, tirar o piso do
modelo) e ficou de fora por isso; o que não muda o resultado (desenrolar o laço das faces, um limite
barato para pular o piso) renderia décimos de milissegundo. O caminho de verdade é tirar essa conta do
GDScript (GDExtension ou compute), que é item do roadmap. O tick do EF5 cabe no orçamento: com um tick
e um passo de vento no mesmo frame, o frame leva de 11 a 15 ms.

### 4.4 Densidade · medida, não cortada

Depois do SOR os dois passes da densidade (advecção 0,7 ms + fontes 1,1 ms) são o maior custo do passo
depois da pressão. Fundir os dois num passe só pouparia uma gravação e uma leitura de 28 MB (estimativa:
0,3 a 0,4 ms), mas obriga o raymarch e a sombra a alternar a textura que leem a cada passo. Rodar a
densidade a 30 Hz pouparia 0,9 ms, mas o funil passaria a andar aos trancos. Nenhum dos dois foi feito.

### 4.5 Revertido ou descartado

- **Cache de pipelines desligado** (`rendering_device/pipeline_cache/enable=false`): testado como
  causa das travadas, não mudou nada, revertido.
- **Jacobi com menos iterações** (10): 2,4 vezes mais barato, mas o erro de perfil sobe para 8,7% e a
  divergência para 0,064. Descartado.
- **SOR com $\omega$ = 1,7** (primeira escolha): mais preciso por varredura, mas a 2 varreduras do limite
  de estabilidade. Trocado por 1,6.
- **Limite barato para pular o piso do modelo** nas forças dos detritos: pelas contas rejeitaria metade
  das chamadas e custaria quase o que poupa. Não implementado.

## 5. Preset automático e governador

- **Na partida, sem `--q`**: o nome do adaptador dá o palpite (`AutoQuality.guess`) e 12 passos do
  solver, com leitura síncrona no fim, dão o tempo do passo. Se passa de 7,5 ms, desce um preset e mede
  de novo; se o preset de cima caberia em 6 ms, sobe. Nesta máquina: palpite `high`, passo de 5,4 a
  5,5 ms, fica no `high`; a medição leva ~0,22 s. O Godot não informa a memória de vídeo.
- **Em execução**: o governador olha o fps mediano de uma janela de 3 s (depois de 8 s de partida e 5 s
  de espera a cada troca). Abaixo de 50 fps, desce um degrau e avisa no HUD:

| Degrau | O que muda | Efeito medido no `high` (render do viewport) |
|---|---|---|
| 1 | raymarch a 80% da resolução e dos passos (960×544 → 768×432) | 2,9 → 2,5 ms |
| 2 | metade das partículas de poeira e de chuva | ~2,5 ms |
| 3 | sombras até 200 m, atlas de 2048 | ~2,6 ms |
| 4 | raymarch a 60% (576×328), um quarto das partículas, sombras até 140 m, sem SSAO | 1,9 a 2,4 ms |

  Nada disso muda a física e a grade do solver nunca muda em execução. O governador só desce. Como
  esta GPU não precisa dele, foi exercitado com `--governor-test=40` (age como se o fps fosse 40) e
  pelos testes sem GPU; não foi visto agindo por necessidade numa máquina lenta.

## 6. Depois

Preset `high`, tela 0, antes e depois alternados, mediana de 3 execuções de 36 s (furacão: 1 execução).
"fps" e "pior intervalo" usam a mesma leitura nas duas versões (o `fps` da linha `PERF`). O "antes"
daqui é mais alto que o da seção 2 (99 contra 83 fps no EF3) porque aquele foi medido na tela
principal, com as travadas.

| | | Antes | Depois |
|---|---|---|---|
| **EF3** | fps mediano | 99 | **152** |
| | pior intervalo de 4 s | 83 | **136** |
| **EF5** | fps mediano | 76 | **135** |
| | pior intervalo de 4 s | 74 | **121** |
| Furacão 5 | fps mediano / pior intervalo | 86 / 80 | 135 / 121 |
| GPU por passo | velocidade | 8,0 a 8,5 ms | 3,4 ms |
| | da qual, pressão | 6,0 ms | 1,4 ms |
| | densidade | 1,9 ms | 1,9 ms |
| GPU por frame | sombra do volume e sonda | 0,4 a 0,6 ms | 0,4 a 0,6 ms |
| | raymarch + composição (EF3 / EF5) | 2,0 / 2,3 ms | 1,9 / 2,2 ms |
| | render do viewport, com o raymarch (EF3 / EF5) | 3,27 / 3,63 ms | 3,23 / 3,61 ms |
| Física, maior tick por segundo (pior intervalo) | EF3 | 5,8 ms (pico 7,0) | 6,4 ms (pico 7,1) |
| | EF5 | 8,9 ms (pico 10,0) | 7,4 ms (pico 8,2) |
| Script do `DebrisManager` por tick (pior intervalo) | EF3 / EF5 | 1,8 / 2,7 ms | 1,9 / 2,6 ms |
| Maior frame depois da partida | EF3 / EF5 | 32 / 26 ms | 32 / 28 ms |
| Percentil 99 do frame, sem limite de fps | EF3 / EF5 | não medido | 20,7 / 17,9 ms |
| Passos de simulação por segundo (mínimo) | | 58,0 a 59,2 | 59,1 a 59,5 |

Execução a execução, o fps mediano foi 99, 88 e 106 → 141, 153 e 152 no EF3, e 76, 85 e 76 → 135, 139 e
117 no EF5; o pior intervalo de todas as execuções de depois foi 111 fps (EF5).

Os outros presets, depois (uma execução por cenário; fps mediano / pior intervalo):

| Preset | EF3 | EF5 | Furacão 5 | Velocidade + densidade | Antes |
|---|---|---|---|---|---|
| `low` | 292 / 263 | 266 / 238 | 277 / 258 | 0,4 + <0,3 ms | 297, 283 e 312 fps: limitado pela CPU, não mudou |
| `medium` | 259 / 243 | 224 / 209 | 253 / 228 | 0,9 + 0,6 ms | 250, 228 e 280 fps: idem |
| `ultra` | 86 / 67 | 68 / 60 | 82 / 70 | 7,7 + 1,6 a 2,6 ms | 44 / 41 no EF3 e 40 / 36 no EF5 (velocidade 10,9 ms) |

**A meta do MVP**, item por item:

- **Frame de no máximo 16,6 ms no pior intervalo de 4 s: atingida.** No pior intervalo o `high` roda a
  136 fps com o EF3 (7,4 ms por frame) e a 121 fps com o EF5 (8,3 ms). Antes: 83 e 74 fps, também
  dentro dos 16,6 ms na média, mas com 3 a 5 ms de folga em vez de 8 a 9: a meta
  da média já era cumprida antes da fase 5; o que mudou foi a folga, o `ultra` e a explicação das travadas.
- **Nenhum engasgo acima de ~50 ms depois dos primeiros segundos: atingida no EF3 e no EF5**, na tela 0:
  o maior frame das seis execuções foi de 32 ms. Em 17 execuções de todos os presets e cenários
  apareceram quatro frames de 40 a 58 ms (58 ms no EF3 do `medium`, 53 ms no furacão do `high`, 46 e 40
  ms em dois EF5), sem script, Jolt nem pipeline fora do normal na linha `ENGASGO`: causa não
  identificada. Na tela principal deste notebook as travadas de 500 ms continuam (seção 3).
- **Simulação a 60 passos/s: atingida** (59,1 a 59,5 medidos em janelas de meio segundo; 60,0 com o fps
  limitado a 60).
- Com `--max-fps 60` o EF3 e o EF5 dão 60,0 fps em todos os intervalos. O percentil 99 fica em 18 a 19
  ms: é a oscilação do limitador (um frame de 18 a 19 ms seguido de um mais curto), com máximo de 22 ms
  no EF5 e um de 27 ms no EF3.
- Sem limite de fps, 1% dos frames passa de 16,6 ms (p99 de 18 a 21 ms): são os frames em que caem
  juntos um tick de física e um passo de vento.

## 7. Exportação

`godot --headless --path . --export-release "Windows Desktop" build/ProjectVortex.exe` gera
`ProjectVortex.exe` (105 MB, o Godot inteiro), `ProjectVortex.pck` (4,1 MB: 29 scripts compilados, 20 kernels
`.comp`, 2 `.glslinc`, 16 shaders da cena, 20 sons) e `ProjectVortex.console.exe` (0,2 MB). Os kernels
entram pelo filtro `*.comp, *.glslinc` do preset: são lidos como texto pelo `GpuKit` e o Godot não os
trata como recurso. Rodando `ProjectVortex.console.exe -- --ef=3 --profile=4 --quit-after=30` fora do
editor: preset escolhido pela GPU (`high`), nenhum erro, 134 a 183 fps durante a passagem do tornado.

## 8. O que sobra

- A densidade (1,8 ms) e a pressão (1,4 ms) são agora os maiores custos do passo; a cena e o raymarch
  somam ~3,2 ms; o tick de física, 5 a 8 ms de CPU no EF5.
- No `ultra` o EF5 passou de 40 para 68 fps (pior intervalo: de 36 para 60) e o EF3 de 44 para 86, com p99 de 21 a 24 ms: joga-se, mas sem folga.
- Sem limite de fps o percentil 99 do tempo de frame fica em 18 a 21 ms: os frames com tick de física e
  passo de vento juntos pesam 11 a 15 ms e os outros 2 a 5 ms. Com a tela a 60 Hz todo frame tem os dois.
- Quatro frames de 40 a 58 ms em 17 execuções ficaram sem explicação.
- As travadas do `present` na tela de 240 Hz deste notebook continuam lá.

## 9. Reforma das nuvens (dez/2026)

O volume passou de três trechos com luz barata (normal por gradiente + `shadow_tex`) para uma função
de densidade única com luz por amostra (4 amostras de sombra até o sol, espalhamento múltiplo, névoa).
Custa mais. Medido no `high` e no `ultra`, tela 0, tornado atravessando o vilarejo (`--profile=4
--quit-after=30`), antes e depois alternados, leituras a partir de t = 8 s; a máquina varia ±10–20%.

| | | Antes | Depois |
|---|---|---|---|
| **EF3 `high`** | fps: pior intervalo de 4 s / mediana | 132–136 / 168–181 | **149–164 / 165–177** |
| | raymarch (ms) | 1,5 a 1,7 | 1,8 a 2,2 |
| **EF5 `high`** | fps: pior intervalo / mediana | 109–116 / 120–146 | **115–118 / 132–144** |
| | raymarch (ms) | 1,6 a 2,0 | 2,0 a 2,9 |
| **EF5 `ultra`** | fps: pior intervalo / mediana | 58 / 62 (1 execução) | **67 / 68 (1 execução)** |
| | raymarch (ms) | 2,0 a 2,9 | 2,1 a 3,2 |
| Furacão 3 `high` | raymarch (ms) | n/m | 1,3 a 1,4 |

A composição (com a névoa em resolução cheia) ficou em 0,4 ms e a sombra do solver (`wind:light`) em
0,3 a 0,7 ms, como antes. Metas: até ~4,5 ms de raymarch + sombra + composição no `high`, pior
intervalo acima de 75 fps no `high` e de 55 no `ultra`.

Linhas `PERF` (depois):

```
ef3_1: PERF t=16.1s fps=165.5 sim=59.8 Hz volume=960x544 | cena 1.1 · wind:raymarch 2.0 · wind:volume_end 0.4 · render méd cpu 1.21 gpu 3.58 ms · fps int=165.9
ef3_1: PERF t=24.1s fps=152.0 sim=60.0 Hz volume=960x544 | cena 1.1 · wind:raymarch 2.2 · wind:volume_end 0.4 · render méd cpu 1.04 gpu 3.82 ms · fps int=118.7
ef5_1: PERF t=16.0s fps=132.7 sim=61.4 Hz volume=960x544 | cena 1.2 · wind:raymarch 2.5 · wind:volume_end 0.4 · render méd cpu 0.99 gpu 4.03 ms · fps int=142.2
ef5_1: PERF t=24.0s fps=121.7 sim=59.8 Hz volume=960x544 | wind:velocity 3.5 · wind:density 1.3 · wind:light 0.4 · cena 1.3 · wind:raymarch 2.9 · wind:volume_end 0.4 · render méd cpu 0.88 gpu 4.64 ms · fps int=104.8
ultra_ef5: PERF t=16.0s fps=72.7 sim=60.9 Hz volume=1056x600 | wind:velocity 7.8 · wind:density 1.3 · wind:light 0.6 · cena 1.3 · wind:raymarch 2.6 · wind:volume_end 0.4 · render méd cpu 1.01 gpu 4.47 ms · fps int=77.8
ultra_ef5: PERF t=24.0s fps=68.2 sim=58.5 Hz volume=1056x600 | wind:velocity 7.8 · wind:density 1.3 · wind:light 0.6 · cena 1.5 · wind:raymarch 3.2 · wind:volume_end 0.4 · render méd cpu 0.94 gpu 5.13 ms · fps int=54.9
```

O que foi feito para caber:

- **Salto de vazio**: o raio só anda em quatro trechos (caixa, cilindro do funil, cilindro da
  nuvem-parede, laje da nuvem) e a laje é cortada na borda da tempestade; o passo cresce com a distância.
- **Rejeição barata antes das texturas**: ponto abaixo da nuvem e fora do raio máximo do funil
  (`funnel_reach`, sem `atan`) sai sem ler nada; a erosão só é lida perto da superfície.
- **Luz só onde chega**: amostra tapada pela camada de nuvem não marcha até o sol; amostra só de
  poeira usa a `shadow_tex` do solver em vez da marcha.
- Sombra de 5 para 4 amostras, corte da transmissão de 1% para 2%, alcance de 4,5 para 3,2 km.
- **Preset `ultra`: `steps` de 96 para 80.** Com 96 o EF5 caía a 47 fps e, abaixo de 60, o laço dá
  dois passos de vento por frame (7,8 ms cada no `ultra`), o que derruba mais ainda.

Com isso o `high` ficou dentro da meta (raymarch de até 2,9 ms no EF5) e o `ultra` acima de 55 fps.
Uma medição intermediária, antes desses cortes, dava 3,6 a 6,1 ms no EF5 `high` e 36 a 47 fps no `ultra`.

## 10. "O que ainda parece CG" e pós-processamento por preset (dez/2026)

**Aviso sobre os números desta seção.** No meio do trabalho outro programa (um segundo Godot e o
Blender, de outra tarefa) passou a usar a GPU a 96% na mesma máquina. Só as medições marcadas
"limpa" foram feitas sem ele; as outras têm o ruído dele, e várias (fps de 17 a 30 em qualquer preset,
inclusive `--post=antes`) foram descartadas por inteiro. **O orçamento pedido (`high` EF5 ≥ 75 fps no
pior intervalo, `ultra` EF5 ≥ 50) não pôde ser confirmado no fim.**

### Linha de base (limpa, antes de qualquer mudança)

| Cenário | fps mediano / pior intervalo | raymarch |
|---|---|---|
| `high` EF3 (2 execuções) | 135–150 / 115–134 | 1,9 ms |
| `high` EF5 (2) | 112–123 / 103–116 | 2,8–3,2 ms |
| `ultra` EF5 (2) | 55–65 / 48–50 | 1,7–3,6 ms |
| `low` EF5 · `medium` EF5 | 259 / 234 · 210 / 198 | 1,2 · 1,6 ms |

O `ultra` EF5 já estava no limite de 50 fps antes desta tarefa (a seção 9 dava 67; a máquina varia).

### Custo do volume novo

Vista fixa e próxima de um EF5 parado (câmera a 150 m, a nuvem de detritos ocupando boa parte da
tela; `bench.sh`, alternando): raymarch de ~3,5 ms (código de antes) para ~4,7 a 5,5 ms; a nuvem de
detritos sozinha ~0,8 a 1,1 ms (`--look=debris=0` para comparar). Cortes feitos: grão só onde a
nuvem é densa, passo 2,5× maior onde só há detritos, variação larga da base lida uma vez por raio,
segunda escala da base só a menos de 1,3 km. Primeiras execuções do EF5 `high` atravessando o
vilarejo com o volume novo (parcialmente com concorrência): 92–106 fps de mediana, 86–98 no pior
intervalo, raymarch 4,1–4,9 ms.

### Pós-processamento: o que entrou

| Efeito | Presets | Custo medido | Ganho visual |
|---|---|---|---|
| SSAO qualidade alta (q3, meia resolução) | `high`, `ultra` | não separável do ruído (EF5 `high`: pior intervalo 79 contra 86–98 de base, com concorrência) | assenta melhor casas, carros e cercas no chão |
| SSIL q2 meia resolução | `high`, `ultra` | idem (pior 88 contra 86–98); vista fixa: dentro do ruído de ±0,7 ms | parede ao sol devolve luz morna para o chão e as sombras do beiral e do carro abrem um pouco |
| Debanding | `high`, `ultra` | nenhum mensurável | tira o degrau de cor no céu escuro e na névoa |
| SMAA (mantido), SSAO q2, glow 0,25 | todos | como antes | — |

`low` e `medium` ficam no perfil de antes (o teste confere que não ganham nada caro).

### Avaliados e descartados

| Efeito | Motivo |
|---|---|
| TAA | roda depois do `CompositorEffect` e apaga os riscos de chuva desenhados na composição (visto no screenshot); borra o volume, que já tem filtro temporal próprio |
| MSAA 2×/4× | não alisa o que mais serrilha (volume, que é composto depois; folhagem alpha); a medição limpa não saiu (concorrência); 4× custou visivelmente na medição suja (cena 4,2 contra 2,6 ms) |
| FXAA | mais barato que o SMAA (custo não separado do ruído), mas alisa menos as ripas e os cabos; sem ganho de luz |
| SDFGI | −15 a −25% de fps no EF5 `high` (82 contra 92–106 de mediana) e não acompanha peças que voam |
| SSIL q3 | pior intervalo de 68 fps no EF5 `high` (contra 88 do q2) para diferença pequena |
| SSAO em resolução cheia | sem diferença visível contra a meia resolução no q3 |
| Penumbra do sol (PCSS, `sun_angle` 0,5–1°) e filtro 4–5 | sombra de grama e cerca mais mole, pouco visível com o sol fraco sob a tempestade; custo não separado do ruído. Fica em `--post=…,sun_angle=0.5` e no painel `G` |
| Atlas de 8192 | nenhuma diferença visível com 4 cascatas até 340 m |
| SSR (asfalto molhado) | o reflexo do céu escuro quase não aparece; medição só com concorrência |
| Exposição automática | bombeia com o relâmpago e quebra as razões de luminância calibradas do volume (guia §3.7) |
| Nitidez (FSR/CAS) | o Godot 4.8 só aplica a nitidez com escala 3D por FSR; a 100% de escala não há passe para afiar |
| Sombra de contato | existe no 4.8 (`rendering/lights_and_shadows/contact_shadow/enabled`), mas é configuração de projeto lida na partida, não por preset; não avaliada |
| Glow com limiar mais baixo / mais forte | a faixa clara do horizonte (HDR 2,6) virava um halo largo sobre o funil |

Tudo é ligável por `--post=<perfil>,chave=valor` (ex.: `--post=antes,ssil=1`) e, em parte, no painel `G`
(anti-aliasing, SSAO, SSIL, penumbra, glow). O governador, a partir do primeiro degrau, volta ao
pós-processamento básico (`WorldEnv.limit_post`).

### Protocolo das razões de luz (vistas `frente`, `contra`, `lado`)

EF3 parado em 0,0, `--q=high --no-rain --lightning-every=9999 --shot-after=12`, câmera a 300 m e 8 m de
altura olhando para (0, 70, 0): `frente` em (−178, 8, 241), `contra` em (178, 8, −241), `lado` em
(241, 8, 178). Retângulos (frações da tela): funil 0,44–0,56 × 0,40–0,55 (frente) e 0,46–0,54 × 0,40–0,55
(contra); horizonte 0,0–0,3 × 0,45–0,60; base 0,3–0,7 × 0,0–0,12.
