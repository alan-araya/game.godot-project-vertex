# Roadmap

Estado em 01/12/2026: **MVP fechado** (fase 5). O que já existe está em [FISICA.md](FISICA.md); as
medições de desempenho, em [DESEMPENHO.md](DESEMPENHO.md).

## Feito

- Campo de vento na GPU: modelo analítico + solver euleriano relaxado, obstáculos por mapa de alturas.
- Funil de condensação físico, poeira, camada de nuvem, raymarch volumétrico com sombra.
- Vilarejo procedural: casas em painéis com falha progressiva, galpões, árvores, cercas, postes,
  carros, móveis e objetos soltos.
- Aerodinâmica de corpo rígido (placa, autorrotação, Magnus, decolagem) e partículas no mesmo vento.
- Modo furacão (vento reto), presets EF0–EF5 autocalibrados, tornado dirigível.
- 107 verificações sem GPU + autoteste da GPU.
- Destruição fina (fase 3): peça solta que quebra, árvore que parte no tronco, míssil de vento, vidro.
- Atmosfera, som e controle (fase 4): chuva e granizo no vento, raio e trovão, cabos entre os postes,
  som sintetizado, painel de ajustes ao vivo e tela inicial.
- Otimização e fechamento (fase 5): pressão por SOR vermelho-preto, preset escolhido pela GPU, governador
  de qualidade, executável para Windows, árvore solta com aerodinâmica própria, carro com forma de carro.

## Fases até o MVP

A fase 1 é o que está em "Feito" (que já soma as fases 2 a 5). O MVP é a fase 5 fechada: um executável que alguém abre, escolhe a
tempestade e vê um tornado crível destruir um vilarejo crível, a 60 fps na RTX 4060, com som.

Cada fase termina com: testes sem GPU e `--selftest` passando, medição de desempenho no preset `high`,
imagens novas em `docs/media/`, documentação atualizada e um commit.

### Fase 2: imagem (árvores, luz, materiais) · feita em 01/12/2026

Imagens: [rua antes](media/fase2-rua-calma.png), [rua com o tornado](media/fase2-rua-tornado.png),
[vilarejo](media/fase2-vilarejo.png), [árvores](media/fase2-arvores.png).

- **Árvores**: malha gerada em código (`TreeBuilder`): tronco cônico com raízes, dois níveis de galhos,
  folhagem em tufos recortados no shader. Quatro espécies (carvalho, álamo, conífera, arbusto), três
  malhas por espécie reusadas, 1,0 a 3,2 mil triângulos cada. Balançam com o vento da simulação
  (verga, galhos com fase própria, tremor das folhas). A física não mudou: um corpo rígido só, mesmas
  formas de colisão e fórmulas; o arbusto é a mesma árvore com 38% da altura.
- **Luz**: céu de tempestade em shader próprio (zênite ardósia, faixa clara e quente do lado do sol),
  sol baixo com 4 cascatas de sombra até 340 m, ambiente meio céu, meio cor fixa. **Sombra do funil e
  da nuvem de detritos** no chão, nas casas e nas árvores, lida da `shadow_tex` da simulação (uniform
  global `wind_shadow`), encadeando três leituras ao longo do raio do sol (alcance de ~330 m).
- **Materiais procedurais**: ripas de revestimento com rodapé, telha asfáltica em fiadas (verso de
  OSB), concreto, tijolo, madeira (cerca de ripas recortada no shader, poste, caixote), casca. Chão sem
  repetição visível (camadas de ruído em escalas e giros que não coincidem), com falhas de terra,
  trilhas, acostamento irregular, trincas e trilhas de roda no asfalto.
- **Casas**: janelas com moldura, travessas, vidro e cortina; porta almofadada; patamar, degrau e
  cobertura de entrada; venezianas; guarnição de canto; testeira, calha, tabeira e cumeeira; janelinha
  do sótão; capa da chaminé. Tudo enfeite sem colisão preso à peça (voa com ela).
- **Custo** (preset `high`, 1600×900, RTX 4060 Laptop, tornado sobre o vilarejo, 12 janelas de 5 s
  alternando com a base): 102,7 → 94,4 fps na média (−8%), 99,3 → 92,6 na mediana (−7%).

Ficou de fora:

- Sombra analítica do funil **acima** da caixa (128 a 220 m): com o sol a 19° ela cai a mais de 370 m
  do tornado, fora do vilarejo. A camada de nuvem também não sombreia a cena (o sol entra por baixo dela).
- Carros, móveis e lixeiras continuam caixas de cor lisa (agora com `paint.gdshader`, que recebe a
  sombra do volume). Sem modelos melhores.
- SSIL e SDFGI: medidos (−12% e −25% de fps) e deixados desligados.
- A folhagem não recebe sombra projetada (`shadows_disabled`): em tufos de 80 faces a sombra própria
  aparecia facetada. Ela projeta sombra normalmente.
- De muito perto o chão é borrado: o ruído de 64³ não tem detalhe de folha de grama. Grama 3D segue
  no item "Imagem e som".
- O céu é estático (sem nuvens que andam além da camada do raymarch).

### Fase 3: destruição fina · feita em 01/12/2026

Imagens: [painéis virando tábuas](media/fase3-quebra.png), [árvore partida](media/fase3-arvore-partida.png),
[vilarejo depois da passagem](media/fase3-vilarejo.png). Regras, fórmulas e limiares: [FISICA.md, seção 6](FISICA.md).

- **Peça solta quebra ao bater**: painel de parede e de telhado, parede interna, empena e cerca viram 3 a
  6 tábuas ou placas; galpão e trailer viram 5 placas, que ainda quebram uma vez. Limiar de 8,4 m/s de
  variação brusca de velocidade, tirado da energia de flexão da madeira. Massa conservada, mesmo
  material e padrão, lascas e pó. O impacto é achado comparando a velocidade entre duas atualizações do
  rodízio (sem sinal de contato).
- **Árvore parte no tronco**: critério do ForestGALES (momento de quebra ∝ d³ contra o de tombamento
  ∝ massa do fuste). No vilarejo padrão 7 de 46 partem; o toco fica, a copa vira o corpo solto. Galhos
  e folhas saem como partícula a partir de 27 e 33 m/s.
- **Míssil de vento**: detrito a mais de 15 m/s que bate numa peça presa tira resistência dela na
  proporção da energia (6,8 kJ do ensaio de abrigo soltam um painel de parede nominal).
- **Vidro**: estilhaça a 43 m/s ±10% ou com um impacto, e a casa passa a contar como aberta.
- **Testes**: 45 → 85 verificações.
- **Dano agregado** (antes → depois): EF1 0 → 0% · EF2 18 → 26–30% · EF3 57 → 65–68% · EF4 74 → 77–83% ·
  EF5 88 → 96%. A maior parte da subida é o vidro abrindo a casa (o telhado sai com 46 m/s em vez de 53).
- **Custo** (preset `high`, RTX 4060 Laptop): física média no pior intervalo de 4 s: EF3 6,6 → 8,0 ms
  (pico 7,3 → 8,5), EF5 8,7 → 9,4 ms (pico 10,0 → 11,4); 77 a 100 fps durante a passagem, contra 77 a
  105 antes. A medição varia ±1 ms de uma execução para outra.

Ficou de fora:

- A copa da árvore partida quase nunca fica caída ao lado do toco: voa com o vento como a árvore
  desenraizada (a aerodinâmica da árvore é a da fase 1 e a deixa leve demais). Rever a caixa e o
  coeficiente da árvore solta.
- O pedaço não quebra de novo, não colide com os outros detritos (só com o chão e com o que está preso)
  e é reciclado quando o teto enche: em EF4 e EF5 os mais antigos somem do chão.
- Os enfeites da peça (janela, porta, cobertura de entrada, testeira) somem quando ela quebra: não são
  repartidos entre as tábuas.
- O míssil não fura: ou enfraquece ou solta o painel inteiro. Árvore, poste e carro não são alvo.
- Fratura de alvenaria (chaminé) e tensão propagada no grafo de suporte: seguem na lista abaixo.
- A calibração da escala EF não foi refeita para descontar o efeito do vidro (o `v_fail` do telhado
  ainda é o de casa fechada): é uma decisão a tomar, não um ajuste de passagem.
- O limiar de quebra é um só para todas as peças de madeira; $\eta$ = 0,5 e a energia que solta o painel
  são estimativas sem ensaio por trás.

### Fase 4: atmosfera, som e controle · feita em 01/12/2026

Imagens: [chuva na rua](media/fase4-chuva.png), [raio](media/fase4-raio.png),
[cabos](media/fase4-cabos.png), [painel de ajustes](media/fase4-painel.png),
[tela inicial](media/fase4-menu.png). Fórmulas e fontes: [FISICA.md, seção 7](FISICA.md).

- **Chuva e granizo**: partículas na GPU num volume de 72×48×72 m que anda com a câmera, carregadas
  pelo vento da simulação (fora da caixa, por uma cópia reduzida do modelo) com a mesma equação dos
  detritos leves. Gota a 6–9 m/s, granizo a 15–25 m/s, que quica. Riscos alongados na direção da
  velocidade em relação à câmera. Mais densa em volta do tornado (30% de fundo, cheia em 6 raios do
  núcleo) e cheia, quase horizontal, no furacão. O granizo cai em episódios. Quantidade por preset
  (8, 16, 32 e 56 mil gotas). O chão molha: asfalto e terra escurecem e brilham (`rain_wet`).
- **Relâmpago**: raio ramificado gerado em código (canal de 65 pontos e 4 a 8 ramos), da nuvem ao chão
  (70%) ou entre nuvens, a 150–600 m, aceso ~0,15 s em 2 ou 3 pulsos. O clarão vem da direção do raio e
  o trovão chega `d/340` s depois.
- **Som**: 20 arquivos sintetizados por `tools/gen_audio.py` (5,2 MB, nenhum asset de terceiros).
  Rugido do tornado em duas camadas posicionais (mais forte e mais grave com `vmax·intensidade` e com
  a proximidade), vento e assobio pelo vento na câmera, chuva, granizo, madeira, pancada e vidro pelos
  eventos do `DebrisManager` (12 vozes, no máximo 11 eventos por segundo), trovão. Limitador no Master,
  tecla `M`, `--mute`.
- **Painel de ajustes** (tecla `G`): 32 sliders com valor e unidade: modelo do vórtice (pico da classe,
  raio, razão de giro, translação, subvórtices, duas células, base da nuvem), os `TUNABLES` do solver e
  do raymarch, chuva, granizo, relâmpagos e volume. Botão de restaurar. A base da nuvem passou a ser um
  parâmetro vivo nos três lugares que têm de concordar.
- **Tela inicial**: tornado EF0–EF5 ou furacão de categoria 1–5 e o preset, com a cena rodando ao fundo.
  Não aparece nas execuções automáticas.
- **Cabos**: quatro fios por vão entre postes vizinhos (9 vãos), catenária com 2,5% de flecha, balanço
  pelo vento local no shader. Arrebentam quando um dos postes cai: o fio fica pendurado no outro,
  levado pelo vento, e some quando os dois caem.
- **Poeira na base do funil**: fonte extra na camada de influxo onde o vento passa de 38 m/s
  (`dust_base`, no painel).
- **Testes**: 85 → 94 verificações. O `--profile` ganhou as linhas `SOM` e `ATMOSFERA`, o pior frame do
  intervalo e o tempo de render do viewport.
- **Custo** (preset `high`, EF3 sobre o vilarejo, RTX 4060 Laptop, 4 execuções de cada alternadas
  base/novo/novo/base, intervalos de 4 s entre 16 e 28 s): 88,2 → 84,1 fps na média (−5%), 86,2 → 84,8
  na mediana, pior intervalo 81,5 → 75,8 fps. Render do viewport 3,23 → 3,35 ms de GPU. Script de som:
  0,03 ms por frame (pico 0,15). O que entrou no laço principal (chuva, cabos, som): 0,07 ms por frame.

Ficou de fora, ou não ficou bom:

- **Ninguém ouviu o som.** Ele foi escrito e validado só por número: pico, RMS e espectro de cada
  arquivo (`gen_audio.py`) e da saída gravada do Master em EF3, EF5 e furacão (`--audio-dump` +
  `check_audio_dump.py`: pico de −1,5 dBFS, nenhuma amostra no teto, RMS de −16 a −22 dBFS perto da
  tempestade). Isso garante que não estoura e que cada camada está na faixa certa, não que soa bem. A
  mixagem (pesos, tons, quanto de rugido contra quanto de vento) precisa de uma passada de ouvido.
- Som sem reverberação nem abafamento (dentro de casa soa igual), sem efeito Doppler, sem sirene. Quatro
  variações de madeira e três de pancada: num EF5 a repetição deve aparecer. Com o tornado em cima do
  vilarejo 9 em cada 10 eventos são descartados pelo teto.
- (Depois do MVP a chuva deixou de ser partícula: hoje são riscos em espaço de tela no passe de
  composição, ver `scripts/fx/rain.gd`. O item abaixo descreve a versão da fase 4.)
- A chuva atravessa telhados, não espirra no chão e é desenhada antes do raymarch: a gota que está entre
  a câmera e o funil é escurecida por ele. No furacão, de frente para o vento, os riscos convergem para
  um ponto (correto, mas estranho). O chão molha por igual no mapa inteiro; paredes e telhados molham junto (dez/2026), mas sem escorrimento nem lado de barlavento.
- O granizo não bate em nada além do chão e não causa dano.
- O raio não procura o ponto mais alto, não causa dano e o clarão não projeta sombra. A imagem do funil
  estoura para o branco no pico do clarão (o termo do clarão no raymarch é o mesmo de antes).
- Os cabos não têm tração nem colisão: atravessam casas e árvores, não puxam o poste vizinho e a queda
  é uma mistura de duas formas, não um fio simulado. Só postes a menos de 60 m são ligados (o trecho
  de 120 m da rua norte-sul fica sem fio).
- O painel não salva nem carrega ajustes, e mexer no pico troca o rótulo da classe no HUD. A tela inicial
  não escolhe semente nem detalhe do vilarejo; trocar de preset recarrega a cena (~1 s).
- A poeira da base é ajuste visual (sem medida por trás) e pode tampar a parte de baixo do funil num EF5.
- Engasgos de ~140 ms (vários nos primeiros 6 s, um par perto dos 21 s) existem desde antes desta fase:
  ficam para a fase 5, que agora tem o `pior frame` na linha `PERF` para medir.

### Fase 5: otimização e fechamento do MVP · feita em 01/12/2026

Imagens: [EF3](media/mvp-ef3.png), [EF5](media/mvp-ef5.png), [furacão](media/mvp-furacao.png),
[rua](media/mvp-rua.png), [carro](media/fase5-carro.png), [clarão do raio](media/fase5-raio.png).
Medições, o que foi tentado e o que foi revertido: [DESEMPENHO.md](DESEMPENHO.md).

- **Meta do MVP atingida** no preset `high`, RTX 4060 Laptop, 1600×900: no pior intervalo de 4 s,
  136 fps com o EF3 e 121 fps com o EF5 sobre o vilarejo (antes: 83 e 74), simulação a 60 passos/s, nenhum
  frame acima de 50 ms depois da partida (o maior: 32 ms).
- **Solver**: a pressão passou de 30 iterações de Jacobi para 8 varreduras de SOR vermelho-preto no
  lugar ($\omega$ = 1,6). O passo de velocidade caiu de 8,0 para 3,4 ms de GPU (a pressão, de 6,0 para
  1,4 ms), com erro de perfil menor no autoteste (5,8% contra 6,9% no `high`) e a mesma divergência
  residual. O Jacobi ficou como `--pressure=jacobi`.
- **Engasgos**: os de "~140 ms" das fases anteriores eram travadas de ~500 ms do `present` na tela
  principal deste notebook (painel de 240 Hz); o `delta` do Godot, cortado em 133 ms, escondia o tamanho.
  Acontecem num projeto vazio e somem na outra tela (`--screen 0`). Medido lá, o EF3 e o EF5 do `high`
  não têm frame acima de 32 ms: não foi preciso pré-aquecer materiais nem criar pool de corpos. (Em 17
  execuções de todos os presets sobraram quatro frames de 40 a 58 ms, sem causa identificada.)
- **Preset automático**: sem `--q`, o nome da GPU dá o palpite e 12 passos do solver, medidos na partida
  (~0,2 s), confirmam. Em execução, um governador baixa em 4 degraus o que não muda a física (raymarch,
  partículas, sombras, oclusão de ambiente) se o fps mediano ficar abaixo de 50 por 3 s, e avisa no HUD.
- **Pendências fechadas**: a árvore solta ganhou o arrasto de copa do HWIND e perdeu a sustentação de
  placa (a copa partida para a 20–40 m do toco; voava mais de 140 m); o clarão do relâmpago vem da
  direção do raio e não estoura mais o funil; janela, porta e guarnições são repartidas entre as tábuas
  quando o painel quebra; o carro tem carroceria, cabine com vidros, rodas e faróis; móveis, lixeiras e
  fardos ganharam enfeites.
- **Exportação**: `build/ProjectVortex.exe` (105 MB) + `ProjectVortex.pck` (4,1 MB), testado fora do editor.
- **Testes**: 94 → 107 verificações.

Ficou de fora, ou não ficou bom:

- **Física no EF5**: o tick ainda custa de 5 a 8 ms (2,5 ms do script do `DebrisManager`, a 11,5 µs por
  peça atualizada; o resto é a sincronização dos corpos com a cena e o Jolt). Medido, não cortado: os
  ganhos possíveis sem mudar o resultado eram de décimos de ms. Sem limite de fps o percentil 99 do
  frame fica em 18–21 ms (com o fps limitado a 60, dá 60,0 em todos os intervalos).
- **Densidade**: os dois passes (1,8 ms) viraram o maior custo do passo depois da pressão. Fundir os dois
  num só exige alternar as texturas que o raymarch lê; não foi feito.
- **Multigrid, projeção só perto do vórtice, grade MAC**: não tentados. O SOR já deixou a pressão em
  1,4 ms; a divergência residual (68%) é limite da grade colocada e só a MAC resolve.
- **Preset automático e governador** foram testados numa GPU só (esta). A tabela de palpites por nome
  é estimativa, o Godot não informa a memória de vídeo e o governador só desce: não volta a subir.
- **Travadas do `present`** no painel de 240 Hz deste notebook: causa não encontrada (é do sistema ou do
  driver, não do projeto); contornadas com `--screen`.
- A árvore solta continua uma caixa (não deita os galhos); o carro não perde vidro nem roda; os
  enfeites são cortados em fatias retas; o som continua sem ter sido ouvido por ninguém.

### Reforma das nuvens e do funil · feita em 02/12/2026

O dono testou o MVP e pediu nuvens "reais". Guia de arte: `docs/pesquisa/07-referencias-visuais.md`
(a lista de verificação de 25 itens foi o critério). Imagens: `docs/media/nuvens-*.png`
(`nuvens-antes-ef5-longe.png` é a mesma vista antes da reforma).

Feito:

- **Uma função de densidade** para o volume inteiro (`inc/cloud_shape.glslinc`), sem emenda no topo
  da caixa; o condensado do solver virou perturbação da borda.
- **Estrutura de tempestade**: base com relevo, nuvem-parede com lóbulos e cauda, colarinho em curva,
  borda da tempestade com fenda clara do lado do sol, cortina de chuva distante, fragmentos soltos sob a
  parede. Ruído de nuvem próprio (Perlin-Worley 96³ gerado na partida).
- **Funil**: erosão da borda levada pelo giro do próprio modelo (sem faixas periódicas), núcleo oco
  (a muleta `inside_clear` ficou desligada), eixo curvo acima de 100 m, subvórtices no desenho.
- **Luz**: sombra própria até o sol, espalhamento múltiplo aproximado, fase dupla, ambiente vindo do
  horizonte; o funil é claro de frente e silhueta em contraluz (razões medidas em `docs/FISICA.md` 3.1).
- **Horizonte**: névoa única para cena, céu e nuvem (some a faixa preta; o chão vai além do plano
  distante e some na névoa); a faixa creme do lado do sol é o elemento mais claro.
- **Furacão**: teto baixo e cinza, scud correndo com o vento, névoa em bandas, sem sol direto.

Ficou devendo (em ordem do que mais se nota):

- **EF0–EF1 não é uma corda fina e torta**: a física dá um cone curto pendurado na nuvem (o funil não
  chega ao chão) e foi isso que ficou. Uma corda exigiria um vórtice mais estreito ou base mais baixa.
- **A nuvem de detritos ainda é um disco baixo e liso** (fonte do solver): tem a cor do solo e está
  granulada, mas falta a forma de tigela que sobe pelo funil e mais translucidez.
- **A base da nuvem tem células de tamanho parecido** (Worley de um período só): de perto lê-se o
  padrão. Faltam duas escalas descorrelacionadas e estrias laminares.
- **De dentro do funil** vê-se o tubo e os anéis, mas com pouco contraste; falta a luz de relâmpago
  por dentro e os pequenos vórtices na borda de baixo (relato de Keller).
- **Sem medição de fantasma do filtro temporal** com câmera em movimento rápido (só inspeção em
  `--cam=cinema`); a perturbação do solver na borda é sutil.
- A sombra da camada de nuvem não chega à cena; vista de cima (acima de 400 m) a tempestade é uma laje
  de topo bojudo, sem torre nem bigorna.

### O que ainda parecia computação gráfica + pós-processamento por preset · dez/2026

Feito (imagens `docs/media/cg-*.png` e `pos-rua-*.png`; medições em `docs/DESEMPENHO.md`, seção 10):

- **Nuvem de detritos analítica** (`debris_sigma`): saia translúcida e granulada de ~3,8 vezes a largura
  do funil no chão (EF3 e EF5), mais alta junto ao funil; bainha no EF5; a poeira do solver caiu de 1,5
  para 0,5 e só acrescenta rastro e sombra.
- **Tornado fraco**: o funil pendente fica opaco só ~14 m de cabeça de pressão para dentro da superfície
  física (que não mudou: `funnel_radius` e `_test_funnel` iguais), serpenteia desde a ponta, e uma
  coluna tênue de poeira liga o chão a ele.
- **Lado de sombra do funil**: luz de preenchimento por difusão (duas correntes) com termo angular.
- **Base**: segunda escala de células (311 m) e regiões mais claras e mais escuras (~2,6 km).
- **De dentro do funil**: o centro deixou de ser névoa (núcleo oco ao quadrado no desenho), anéis na
  face interna, relâmpago que acende o tubo inteiro.
- **Chão**: cada camada de ruído vai para a média antes de serrilhar (sem grade de longe, sem arcos de
  perto); manchas de terra mais escuras e de borda mole longe.
- Scud que sobe sob a nuvem-parede, fenda clara que abraça a parede do lado do sol, face de cima em
  patamares perto da borda.
- **Pós-processamento por preset** (`SimConfig.POST`): `high` e `ultra` com SSAO alto, SSIL, penumbra
  do sol e debanding; `--post=...` e o painel `G` para comparar.

Ficou devendo:

- O volume ficou mais caro (nuvem de detritos ~0,5 a 1 ms de raymarch numa vista próxima do EF5); o
  `ultra` já estava no limite de 50 fps no EF5 antes disto.
- A vista "de lado, de dentro do funil" continua névoa uniforme: a parede interna fica a 8 m e é lisa.
- A sombra do funil no chão continua vindo só da caixa do solver (não há sombra acima de 128 m).
- Scud e fenda clara são forma, sem dinâmica própria; a face de cima em patamares não tem torre.
- As medições de custo do pós-processamento foram feitas com outro programa usando a GPU ao mesmo
  tempo: as diferenças abaixo de ~0,7 ms não se resolvem.

## Depois do MVP

O que vem a seguir, por ordem do que mais se nota:

1. **Ouvir e mixar o som** (uma tarde com fones): pesos, tons, reverberação, sirene.
2. **Grade MAC** no solver (projeção exata) e **caixa que anda com o tornado** (vilarejo maior).
3. **Destruição mais fina** (lista abaixo): alvenaria, furo de míssil, tensão propagada.
4. **Física mais barata**: forças dos detritos em GDExtension ou em compute (enviar posições, ler forças).
5. **Furacão de verdade** (perfil de Holland com olho) e a câmara de Ward como modo laboratório.
6. Validar o preset automático em outras GPUs (integrada, AMD, Intel) e exportar para Linux.

## Depois do MVP: destruição mais fina (o "engine de destruição")

1. **Fratura Voronoi pré-calculada** para alvenaria (chaminé, muro): Blender Cell Fracture → glTF, ou o
   addon `robertvaradan/voronoishatter` (MIT). Ver [pesquisa/06](pesquisa/06-destruicao-e-corpos-rigidos.md).
2. **Tensão propagada no grafo de suporte.** Hoje a carga é local por peça. O solver de tensão do
   NVIDIA Blast distribui a carga pelo caminho até o chão: paredes de baixo sentiriam o telhado puxando.
3. **Quebra mais fina**: segundo nível para as tábuas, enfeites repartidos entre os pedaços, furo de
   míssil na parede em vez de soltar o painel, dano de impacto em árvore, poste e carro.
4. **Árvore solta com forma de árvore**: a fase 5 deu a ela o arrasto de copa porosa (não voa mais
   100 m), mas o corpo ainda é uma caixa: falta a copa que deita e se enrosca.
5. **Recalibrar os `v_fail` pela escala EF com o vidro no modelo** (hoje o vidro soma por cima).

## Vento

- **Grade escalonada (MAC)** no lugar da colocada: projeção exata (hoje sobra ~55% da divergência).
  O Project Dracarys já tem os kernels `mac_*`; é portar.
- **Caixa que anda com o tornado** (em passos inteiros de célula): mesma resolução, tornado sempre
  dentro da grade, vilarejo maior.
- **Acoplamento de volta dos detritos**: a carga de detritos tira quantidade de movimento do ar junto
  ao chão (Lewellen 2008). Um campo de "massa de detritos" na grade já daria o efeito.
- **Câmara de Ward** como modo laboratório: influxo rotativo + exaustão, sem modelo imposto, para ver
  a transição de uma para duas células e os subvórtices nascerem sozinhos com a razão de giro.
- **Furacão de verdade**: perfil de Holland (1980) em escala de tempestade, com a parede do olho
  passando pelo vilarejo (o vento vira 180°), maré de tempestade e chuva.
- Amostragem do vento nos corpos por um "gather" na GPU (enviar posições, ler de volta 16 KB) em vez
  da sonda de 4 m.

### Árvores de modelos prontos · feita em 02/12/2026

Imagens: [antes](media/arvores-antes.png), [calma](media/arvores-novas-calma.png),
[vento](media/arvores-novas-vento.png), [copa raleando](media/arvores-copa-raleando.png),
[galho quebrado](media/arvores-galho-quebrado.png), [tronco partido](media/arvores-tronco-partido.png),
[vilarejo](media/arvores-vilarejo.png).

- **Modelos**: "Oak tree" (massive-graphisme) e "Juniper" (evolveduk), CC BY 4.0, preparados por
  `tools/blender/prep_tree.py` (sem passo manual): carvalho, álamo e arbusto saem do carvalho deformado,
  a conífera do junípero com a folhagem copiada. 12 malhas de 2,6 a 3,1 mil triângulos, LOD 1 por
  subconjunto de índices, 9,2 MB em `assets/trees` (6,0 MB de `.glb`). Sem os assets, o gerador antigo.
- **Folhas que se soltam**: a copa rala de 26,8 m/s até quase nua no grau de dano 5; os cartões somem
  sempre na mesma ordem e saem como partícula com o sprite do próprio atlas.
- **Galhos que quebram**: 4 a 5 galhos principais por árvore saem um a um de 33,1 a 53 m/s, somem da
  malha e viram corpos rígidos com a massa do modelo descontada da árvore.
- **Área da copa** cai com o que se foi; a resistência é calibrada com a copa do `v_fail`. Dano agregado
  (semente 7, `high`, 46 s): EF1 0% · EF2 30 → 29% · EF3 68 → 65% · EF4 82 → 82% · EF5 96 → 96%.
- **Testes**: 131 → 146 verificações.

Ficou devendo: a conífera é um junípero colunar (não há pinheiro de verdade); o álamo é o carvalho
espremido (copa de carvalho em coluna); casca ainda lisa de perto (textura de 1024² esticada no tronco
grosso, sem normal map no carvalho); o galho que sai deixa a junta aberta no tronco por um instante de
visão próxima (não há tampa); o toco usa o corte por plano e a coroa de lascas de antes; só galhos
principais viram corpo (os raminhos continuam partícula); nenhuma folha recebe sombra.

### Sujeira do chão e detritos leves com forma · feita em 02/12/2026

Imagens: [antes, de perto](media/sujeira-antes-perto.png), [depois, de perto](media/sujeira-perto.png),
[rua](media/sujeira-rua.png), [no ar](media/sujeira-no-ar.png), [vilarejo depois da passagem](media/sujeira-depois.png),
[atlas](media/sujeira-atlas.png).

- **Atlas** de 8 × 4 células de 128 px gerado em código (`tools/gen_debris_atlas.py`): folhas verdes
  (cinza, pintadas pela copa) e secas, raminho de agulha, lascas, tábuas, gravetos, casca, tábua pintada,
  telha asfáltica, revestimento, isolante, papel, plástico, cacos de vidro, torrões, palha, capim,
  cascalho e alvenaria. Substitui o recorte de `leaf_sprites.png` (uma das folhas de carvalho era quase preta).
- **Categoria por evento** (`DebrisSprites`): telha sai do telhado, revestimento e isolante da parede,
  madeira crua da quebra e do galho, cacos da janela, folha ou agulha da copa; a poeira do chão sorteia
  terra, cascalho, palha, capim e folha. Proporção e tamanho pela célula (folha 5–12 cm, lasca 10–60,
  telha 20–35, papel 10–40, torrão 6–20). A física do voo não mudou.
- **Luz**: verso com outro tom, folha translúcida contra o sol, brilho no vidro, no plástico e no molhado,
  sombra do volume na luz direta e no céu.
- **No chão** a partícula deita, encosta (canto mais baixo a 1,2–2,2 cm) e fica ~10× mais (eventos) ou
  ~12× (60% da poeira); **rastro** de sujeira no chão pelo maior vento a 2 m (`GroundLitter`, 64 × 64).
- **Custo** (EF3, `high`, câmera `street`, 4 execuções alternadas de 38 s): render de GPU 5,29 → 5,37 ms,
  fps do intervalo 118,8 → 117,4, `cena` 1,27 → 1,24 ms: dentro do ruído.
- **Testes**: 146 → 158 verificações.

Ficou devendo: o detrito de perto é um cartão plano (sem espessura real, a tábua quebrada não tem
canto); as células são poucas por categoria e repetem num chão muito coberto; o rastro é por texel de
4 m e só sobe (não lava com a chuva nem é apagado por outra passagem); a folha da poeira cai como
terra (o tau de folha é só dos eventos, de propósito); as tábuas pintadas mostram madeira crua no verso
mesmo quando a peça era de alvenaria (não há verso por categoria).

### Casas em camadas (física e luz no desenho) · feita em 02/12/2026

Imagens (pares antes/depois): [rua](media/casas-antes-rua.png) → [depois](media/casas-rua.png) ·
[janela](media/casas-antes-janela.png) → [depois](media/casas-janela.png) · [fachada](media/casas-fachada.png) ·
[sem telhado](media/casas-antes-sem-telhado.png) → [depois](media/casas-sem-telhado.png) ·
[por dentro](media/casas-antes-dentro.png) → [depois](media/casas-dentro.png) ·
[beiral por baixo](media/casas-antes-beiral.png) → [depois](media/casas-beiral.png) ·
[painéis no chão](media/casas-antes-chao.png) → [depois](media/casas-chao.png) ·
[laje varrida no EF5](media/casas-antes-laje.png) → [depois](media/casas-laje.png) ·
[galpão](media/casas-antes-galpao.png) → [depois](media/casas-galpao.png).

Só shader e enfeite: nenhuma massa, área, ligação, `v_fail` ou sorteio de `_rng`/`_vis` mudou.

- **Parede**: fora, o revestimento de sempre com chuva (`rain_wet`) e oclusão junto ao chão e sob o
  beiral; dentro, gesso pintado (cor por casa, às vezes uma parede de destaque) com rodapé, tomadas,
  interruptores, quadros e a janela ou a porta vista de dentro (`wall_opening`); nas bordas, a seção
  (revestimento, OSB, montante 2×6 a cada 40,6 cm com lã de vidro, gesso; travessa em cima e embaixo).
  As tábuas da quebra levam o mesmo desenho. Parede interna com gesso dos dois lados.
- **Empena**: por dentro, o sótão (montantes sobre o OSB, com profundidade por `frame_hit`).
- **Telhado**: por baixo, OSB entre caibros a cada 61 cm com profundidade; nas bordas, telha, OSB e
  caibro ou vão; molhado, escurece e brilha.
- **Janela**: cômodo atrás do vidro ("interior mapping": requadro, piso, teto, paredes, porta e móvel),
  menos cortinas fechadas; vidro quebrado com cacos só junto à moldura e o cômodo no vão; painel solto
  (`detached`) volta ao vão escuro.
- **Laje** (`slab.gdshader`): borda de concreto, soleira tratada com chumbadores e pregos, soleira da
  parede interna, marcas de três divisórias só de desenho, piso por cômodo (tábua, carpete, vinil,
  cerâmica), flange do vaso e ralo no banheiro, dois tubos (enfeites) saindo do piso.
- **Galpão e trailer**: galpão cinza em chapa trapezoidal galvanizada com ferrugem; depois de
  desmontado, as placas mostram terças e montantes por dentro (galpão) ou lambri (trailer).
- **Custo** (`high`, 36 s, `--screen 0`, base e nova alternadas, 2 de cada): EF3 fps do intervalo
  129,2/122,9 → 125,0/129,7; EF5 110,4/99,8 → 109,5/96,1 (dentro do ruído de ±10%); render de GPU
  5,1 → 5,0 ms (EF3) e 6,4 → 5,9/6,5 ms (EF5); chamadas de desenho ~737 → ~770 (EF3) e ~755 → ~795
  (EF5), objetos +25 (os tubos). `WORLD` igual: peças soltas 696–697 (EF3) e 711–712 (EF5), dano
  66–68% e 96–97%, como a base.

Ficou devendo: não há forro nem tesouras de verdade (com o telhado fora, vê-se direto dentro dos
cômodos; os caibros só existem desenhados na face de baixo do painel); as divisórias extras são só
marcas no piso; o gesso do painel caído fica inteiro e limpo (não rasga nem suja); a seção na borda é
fina demais para ser lida de longe; o vidro visto de dentro é um cinza claro fixo; o cômodo atrás da
janela tem tamanho fixo e não sabe dos cômodos da laje; as placas do galpão desmontado não foram vistas
de perto (o galpão sai voando inteiro e quase nunca quebra ao alcance da câmera).

## Imagem e som

- Modelos melhores de carro e de móveis (Blender ou TextureCraft): o carro ganhou uma malha simples
  gerada em código na fase 5 e os móveis, enfeites; ainda são formas mínimas. As casas e as árvores
  ganharam materiais e malhas procedurais na fase 2; texturas PBR de arquivo (MaterialCraft) só se o
  procedural não bastar.
- Grama 3D deitando com o vento; chuva que respeita telhado e espirra no chão; carro, cerca e
  árvore molhados (parede, telhado e laje já molham).
- Som: passada de ouvido na mixagem (ninguém ouviu ainda), sirene, reverberação e abafamento dentro de
  casa, mais variações de madeira e de metal (SoundCraft para cortar e medir).
- Sombra do funil acima da caixa da simulação e sombra da camada de nuvem na cena (o raymarch já as
  calcula para o próprio volume desde a reforma das nuvens; a cena ainda lê só a `shadow_tex`).
- Nuvens: o que ficou devendo na reforma de dez/2026 (lista na seção da reforma, acima).
- Painel de ajustes: salvar e carregar conjuntos de valores.
- Cabos com tração (o fio puxa o poste vizinho) e raio que cai no ponto mais alto.

## Ciência a conferir

Itens marcados como "não confirmado" na pesquisa que mereciam leitura da fonte original:

- Fórmulas de Baker & Sterling (2017): o PDF não abriu; a forma usada fecha a continuidade, mas a
  constante de $V$ e o termo de pressão são de memória.
- Coeficientes de autorrotação de placa (Tachikawa 1983; Holmes 2004) e os de início de voo de Wills (2002).
- Raio do núcleo e translação típicos por classe EF: hoje são estimativa.
- $k_{vent}$ (fração do déficit de pressão que carrega a casa): há modelos de vazamento publicados.
