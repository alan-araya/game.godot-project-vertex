# Project Vortex

Simulador de tornado e furacão em tempo real, em Godot 4.8. Um campo de vento 3D roda na GPU
(compute shaders) sobre um vilarejo procedural em que tudo é destrutível: as casas se desfazem em
painéis e os painéis em tábuas, árvores são arrancadas ou partem no tronco, cercas, postes e carros
saem voando no mesmo campo de vento que desenha o funil.

![Tornado EF3 atravessando o vilarejo](docs/media/mvp-ef3.png)

Inspirado no [Project Dracarys](https://github.com/alan-araya/game.godot-fire-simulation) (simulação de
fogo), do qual herda a base de compute do Godot (`GpuKit`), o ruído 3D e a estrutura do raymarch.

**Estado: MVP fechado em 01/12/2026** (fase 5). Roda a mais de 100 fps no preset `high` numa RTX 4060
Laptop, com a simulação a 60 passos por segundo. O que ficou de fora está [no fim desta página](#o-que-ficou-de-fora-do-mvp).

## O que tem de real

- **Vórtice de Vatistas** com pressão do equilíbrio ciclostrófico em forma fechada, influxo e corrente
  ascendente que fecham a continuidade, camada limite com o vento máximo a ~4 m do chão, subvórtices
  de sucção e translação.
- **Solver euleriano na GPU** (advecção, confinamento de vorticidade, projeção de pressão por SOR
  vermelho-preto, obstáculos), relaxado para o modelo analítico: o tornado é imposto, as esteiras e a
  turbulência são simuladas.
- **O funil é física**: condensa onde a queda de pressão iguala a pressão hidrostática até a base da
  nuvem. Tornado fraco não tem funil até o chão; o forte vira cunha.
- **Dano calibrado pela Escala Fujita Melhorada**: cada peça da casa falha no vento do seu Grau de Dano
  (telhado ~53 m/s, paredes ~60 m/s), com carga de vento no estilo ASCE 7 e falha progressiva em grafo
  de suporte. O vidro estilhaça antes e abre a casa; detrito rápido enfraquece a parede em que bate.
- **Detritos com aerodinâmica de placa**: força normal por face, autorrotação, Magnus e decolagem do
  chão. Um carro de 1500 kg desliza com ~49 m/s e só decola com ~88 m/s, como nos ensaios publicados.
  A peça solta que bate forte vira tábuas; a árvore solta tem o arrasto de copa porosa do HWIND.
- **Árvores de modelos prontos** (CC BY 4.0, adaptados no Blender): a copa rala com o vento a partir de
  26,8 m/s e as folhas voam no vento da simulação; os galhos principais se soltam um a um a partir de
  33,1 m/s e viram corpos rígidos; o tronco parte ou a raiz cede, como antes.
- **Câmera de voo livre**: voa como um drone (WASD, mouse), atravessa o funil, entra no núcleo com
  uma tecla e pega carona no tornado; a órbita continua no botão esquerdo.
- **Atmosfera**: chuva e granizo sem partículas (riscos em espaço de tela, inclinados pelo vento no
  ponto da câmera: quase horizontais no furacão), chão que molha, relâmpago com raio ramificado e
  trovão atrasado pela distância, cabos
  em catenária que balançam e arrebentam, e som sintetizado em código (rugido, vento, chuva, madeira).
- **Testado**: 146 verificações da física sem GPU e um autoteste que compara o solver da GPU com o
  modelo analítico (erro médio do perfil tangencial: 5,5%).

Fórmulas, fontes e resultados dos testes: [docs/FISICA.md](docs/FISICA.md).
Levantamento bruto da pesquisa: [docs/pesquisa/](docs/pesquisa/). Medições de desempenho:
[docs/DESEMPENHO.md](docs/DESEMPENHO.md). O que vem depois: [docs/ROADMAP.md](docs/ROADMAP.md).

![Cunha de um EF5](docs/media/mvp-ef5.png)

![O tornado chegando pela rua](docs/media/mvp-rua.png)

| | |
|---|---|
| ![Painéis virando tábuas](docs/media/fase3-quebra.png) | ![Árvore partida no tronco](docs/media/fase3-arvore-partida.png) |
| ![Chuva levada pelo vento e cabos entre os postes](docs/media/fase4-chuva.png) | ![Raio ao lado do funil](docs/media/fase5-raio.png) |
| ![A rua antes da tempestade](docs/media/fase2-rua-calma.png) | ![Furacão de categoria 5](docs/media/mvp-furacao.png) |

## Rodar

### O executável (Windows)

`build/ProjectVortex.exe` e `build/ProjectVortex.pck` (os dois na mesma pasta; a pasta `build/` não é
versionada). Precisa de uma GPU com Vulkan. Dois cliques abrem a **tela inicial**; os argumentos da
tabela abaixo valem depois de `--`:

```powershell
.\build\ProjectVortex.exe -- --ef=5 --cam=cinema
.\build\ProjectVortex.console.exe -- --ef=3 --profile=4 --quit-after=30   # com a saída no terminal
```

Para gerar o executável é preciso o Godot 4.8 com os modelos de exportação instalados
(`%APPDATA%\Godot\export_templates\4.8.beta3`) e um preset de exportação. O `export_presets.cfg` não é
versionado (o Godot pode gravar caminhos e chaves nele). Para recriá-lo, salve este texto como
`export_presets.cfg` na raiz do projeto (ou crie um preset "Windows Desktop" no editor, em Projeto →
Exportar, com os mesmos filtros):

```ini
[preset.0]

name="Windows Desktop"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="*.comp, *.glslinc"
exclude_filter="logs/*, shots/*, build/*, docs/*, tools/*, .claude/*"
export_path="build/ProjectVortex.exe"

[preset.0.options]

debug/export_console_wrapper=2
binary_format/embed_pck=false
application/modify_resources=true
application/icon="res://icon.ico"
```

- `include_filter`: os kernels de compute (`.comp`, `.glslinc`) são lidos como texto pelo `GpuKit` e,
  sem isto, não entram no pacote;
- `exclude_filter`: em `logs/` há `.wav` de depuração importados, que iriam junto;
- `export_console_wrapper=2`: gera também o `ProjectVortex.console.exe`, que mostra a saída no terminal;
- `modify_resources=true` e `application/icon`: o Godot 4.8 grava sozinho (sem `rcedit`) o ícone
  `icon.ico` e o nome do projeto no executável. O `icon.ico` (16 a 256 px) é tirado do `icon.svg`;
  a janela usa o mesmo arquivo (`config/windows_native_icon` no `project.godot`).

Depois:

```powershell
& "D:\Godot Global\Godot_v4.8-beta3\Godot_v4.8-beta3_win64_console.exe" --headless --path . --export-release "Windows Desktop" build/ProjectVortex.exe
```

Tamanho: executável de 105 MB (o Godot inteiro) e pacote de 4,1 MB.

### Pelo Godot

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
| `--q=low\|medium\|high\|ultra` | preset de qualidade. **Sem isto o preset é escolhido pela GPU** (veja abaixo) |
| `--detail=1\|2` | casas em paredes inteiras (1) ou em painéis de ~2,7 m (2, padrão) |
| `--still --at=x,z` | tornado parado num ponto |
| `--cam=wide\|street\|chase\|top\|cinema\|close` | câmera inicial |
| `--cam-at=x,y,z --cam-to=x,y,z` | câmera inicial numa posição, olhando para um ponto |
| `--cam-speed=X`, `--cam-sens=X` | velocidade base do voo (m/s, padrão 24) e sensibilidade do olhar (rad/pixel, padrão 0,0022) |
| `--time-scale=0.25` | câmera lenta |
| `--seed=N` | outro vilarejo |
| `--menu` / `--no-menu` | força ou dispensa a tela inicial |
| `--panel` | já abre com o painel de ajustes |
| `--mute` / `--sound` | sem som / com som (execuções com `--selftest`, `--quit-after` ou `--quit-after-shot` já começam mudas) |
| `--rain=X`, `--hail=X` | quantidade de chuva (0 desliga, 1 padrão) e granizo fixo (0 a 1; sem isso, cai em episódios) |
| `--no-rain`, `--no-cables` | desliga a chuva e o granizo, ou os cabos dos postes |
| `--lightning-at=S[,graus,m]` | força um raio aos S segundos (rumo e distância opcionais) |
| `--governor=0\|1` | desliga ou liga o governador de qualidade |
| `--post=perfil,chave=valor` | pós-processamento: o perfil de outro preset (`low`, `medium`, `high`, `ultra`) ou `antes` (o de todos os presets até dez/2026), e/ou chaves avulsas (`aa=none\|fxaa\|smaa\|taa\|msaa2\|msaa4`, `ssao_q=0..4`, `ssil=0\|1`, `sun_angle=graus`, `glow_threshold=...`; lista em `SimConfig.POST_BASE`). Ex.: `--post=antes,ssil=1` |
| `--look=debris=X` | opacidade da nuvem de detritos (1 padrão, 0 tira) |

### Qualidade automática

Sem `--q`, o programa escolhe o preset na partida: o nome da GPU dá um palpite e 12 passos do solver,
medidos em ~0,2 s, confirmam ou corrigem (o passo tem de caber em 7,5 ms). Em execução, um
**governador** acompanha o fps mediano de 3 s; se ele fica abaixo de 50, baixa um degrau do que não muda
a física e avisa no canto do HUD:

1. raymarch a 80% da resolução e dos passos, e o pós-processamento sem os extras dos presets altos;
2. metade das partículas de poeira desenhadas;
3. sombras do sol até 200 m, atlas de 2048;
4. raymarch a 60%, um quarto das partículas, sombras até 140 m, sem oclusão de ambiente.

A grade do solver nunca muda no meio da execução. Com `--q=...` na linha de comando, ou escolhendo
outro preset na tela inicial, nada disso age.

### Controles

| Tecla | Ação |
|---|---|
| `0` a `5` | classe EF (ou categoria, no modo furacão) |
| `T` / `U` | tornado / furacão |
| setas | dirigir o tornado |
| `P` | parar ou soltar o tornado |
| `W` `A` `S` `D` | voar: frente, esquerda, trás, direita (na direção do olhar) |
| `Q` / `E` | descer / subir |
| `Shift`, `Ctrl` | voar 4 vezes mais rápido / 4 vezes mais devagar |
| roda do mouse | velocidade base do voo (1 a 400 m/s; aparece no HUD) |
| botão direito segurado | olhar em volta (o mouse fica capturado até soltar) |
| botão esquerdo arrastando | orbitar em volta do ponto olhado (o tornado, se estiver na mira; senão o chão); com ele segurado, a roda aproxima e afasta |
| botão do meio arrastando | deslocar a câmera de lado |
| `N` / `V` | entrar no núcleo do tornado (no eixo, a 15 m do chão, olhando para cima) / sair para a vista larga dele |
| `F1` a `F4` (ou 1 a 4 do teclado numérico) | vistas: vilarejo, rua, de cima, perseguição |
| `F` | acompanhar o tornado: a câmera pega carona na translação dele e continua livre |
| `C` | câmera automática (órbita); qualquer comando manual a larga, sem pulo |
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
analítico; rode também com `--q=high`.

## Desempenho

Medido em 01/12/2026 numa RTX 4060 Laptop (8 GB), janela 1600×900, sobre o vilarejo padrão (13 casas,
770 peças), dos 10 aos 34 s de cada execução. "fps" é a mediana dos intervalos de 4 s; "pior" é o
intervalo mais lento.

| Preset | Grade | Células | EF3 (fps / pior) | EF5 (fps / pior) | Furacão 5 (fps / pior) | GPU por passo: velocidade + densidade |
|---|---|---|---|---|---|---|
| `low` | 96×48×96 | 0,4 M | 292 / 263 | 266 / 238 | 277 / 258 | 0,4 + <0,3 ms |
| `medium` | 128×64×128 | 1,0 M | 259 / 243 | 224 / 209 | 253 / 228 | 0,9 + 0,6 ms |
| `high` | 192×96×192 | 3,5 M | 152 / 136 | 135 / 121 | 135 / 121 | 3,4 + 1,9 ms |
| `ultra` | 224×112×224 | 5,6 M | 86 / 67 | 68 / 60 | 82 / 70 | 7,7 + 1,6 a 2,6 ms |

No `high` os números do EF3 e do EF5 são a mediana de 3 execuções; os outros, uma execução cada. A
simulação fica sempre entre 59 e 60 passos/s. Com o fps limitado a 60 (`--max-fps 60`), todos os
intervalos dão 60,0 fps no EF3 e no EF5.

O raymarch custa de 1,5 a 2,3 ms, a cena (com as 4 cascatas de sombra) ~1,1 ms e o tick de física de
3 a 8 ms de CPU no pico do EF5. Antes da fase 5 o `high` rodava a 99 fps no EF3 e a 76 no EF5: a troca das
30 iterações de Jacobi da pressão por 8 varreduras de SOR vermelho-preto tirou 4,6 ms de GPU de cada
passo. Método, tabela de antes e depois e tudo o que foi tentado: [docs/DESEMPENHO.md](docs/DESEMPENHO.md).

Se a janela travar meio segundo de vez em quando, sobretudo logo depois de abrir, experimente outra
tela (`--screen 0` antes do `--`): no notebook de desenvolvimento isso acontece no painel de 240 Hz com
qualquer projeto do Godot, até vazio, e não nos monitores externos.

## O que ficou de fora do MVP

Dito sem enfeite. O detalhe de cada item está no [roadmap](docs/ROADMAP.md) e na seção 8 de
[FISICA.md](docs/FISICA.md).

- **Ninguém ouviu o som.** Foi sintetizado e conferido por número (pico, RMS, espectro), não por ouvido.
  A mixagem precisa de uma passada com fones; não há reverberação, Doppler nem sirene.
- **O tornado é imposto**, não nasce de uma tempestade: o solver relaxa para um modelo analítico. O
  furacão é vento reto com rajadas, sem olho nem parede do olho.
- **A caixa do vento é fixa** (256 × 128 × 256 m) e a grade é colocada: a projeção deixa ~68% da
  divergência de cada passo (pequena em valor absoluto, mas uma grade MAC faria melhor).
- **Os detritos não freiam o vento** e os pedaços de peça quebrada não batem uns nos outros; os mais
  antigos são reciclados quando o teto enche (some entulho do chão num EF5).
- **A quebra é pré-definida** (tábuas retas). Alvenaria não fratura, o detrito não fura a parede (solta
  o painel inteiro ou só enfraquece), árvore, poste e carro não sofrem dano de impacto.
- **A árvore solta é uma caixa** com arrasto de copa: para a 20–40 m de onde caiu, mas não deita os
  galhos nem se enrosca nas casas.
- **Carro, móveis e lixeiras são formas mínimas** geradas em código: o carro não perde roda nem vidro.
- **A chuva é um efeito de tela**: some atrás das paredes e, com a câmera debaixo de um teto, as camadas
  de perto não são desenhadas (um raio de física para cima), mas pela janela ela não entra; todos os riscos têm a direção do vento no ponto da câmera;
  não espirra no chão. O granizo não quica nem causa dano, o raio não procura o ponto mais alto e os
  cabos não têm tração.
- **Dentro do funil não há estrutura**: a nuvem condensada é homogênea. Com a câmera lá dentro o
  volume é desenhado com 30% da densidade para dar para ver os detritos e a parede iluminada; olhando
  para cima ainda é quase só cinza. A câmera atravessa casas e árvores (só o chão a segura).
- **O painel de ajustes não salva** e a tela inicial não escolhe semente.
- **Qualidade automática testada numa GPU só.** A tabela de palpites por nome é estimativa, o Godot não
  informa a memória de vídeo e o governador só desce, não volta a subir.
- **Só Windows**, executável sem assinatura e com o ícone padrão.
- **Física do EF5**: o tick custa de 5 a 8 ms (o script de forças em GDScript é o maior pedaço); sem
  limite de fps, 1% dos frames passa de 16,6 ms (percentil 99 de 18 a 21 ms).

## Estrutura

```
scripts/core/     base de compute (GpuKit), presets, qualidade automática
scripts/wind/     modelo do vórtice, solver, sonda GPU→CPU, raymarch
scripts/world/    peças, estruturas, cargas de vento, detritos, quebra, vilarejo, árvores, carro
scripts/fx/       partículas na GPU (detritos), a chuva e o granizo (sem partículas) e o raio
scripts/scene/    câmera de voo livre, céu e luz
scripts/audio/    mixagem do som
scripts/ui/       HUD, painel de ajustes, tela inicial
shaders/compute/  solver e raymarch (GLSL)
shaders/spatial/  materiais procedurais da cena
assets/audio/     sons gerados por tools/gen_audio.py
assets/trees/     árvores adaptadas de modelos CC BY 4.0 (tools/blender/prep_tree.py)
tools/            testes, gerador de áudio e utilitários
docs/             física, desempenho, pesquisa, roadmap
```

O guia para trabalhar no código (arquitetura e armadilhas) está em [CLAUDE.md](CLAUDE.md).

Créditos dos modelos de árvore (modificados; detalhes em [ASSETS_LICENSES.md](ASSETS_LICENSES.md)):
"Oak tree" de massive-graphisme e "Juniper" de evolveduk, no Sketchfab, sob CC BY 4.0.
