# Roadmap

Estado em 01/12/2026: primeira versão jogável. O que já existe está em [FISICA.md](FISICA.md).

## Feito

- Campo de vento na GPU: modelo analítico + solver euleriano relaxado, obstáculos por mapa de alturas.
- Funil de condensação físico, poeira, camada de nuvem, raymarch volumétrico com sombra.
- Vilarejo procedural: casas em painéis com falha progressiva, galpões, árvores, cercas, postes,
  carros, móveis e objetos soltos.
- Aerodinâmica de corpo rígido (placa, autorrotação, Magnus, decolagem) e partículas no mesmo vento.
- Modo furacão (vento reto), presets EF0–EF5 autocalibrados, tornado dirigível.
- 85 verificações sem GPU + autoteste da GPU.
- Destruição fina (fase 3): peça solta que quebra, árvore que parte no tronco, míssil de vento, vidro.

## Fases até o MVP

A fase 1 é o que está em "Feito" (que já soma as fases 2 e 3). O MVP é a fase 5 fechada: um executável que alguém abre, escolhe a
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

### Fase 4: atmosfera, som e controle

- Chuva e granizo levados pelo vento, relâmpago com raio visível, poeira mais densa na base do funil.
- Som: rugido do tornado por distância, vento, madeira quebrando, trovão.
- Painel de ajustes ao vivo (os `TUNABLES` já declarados) e tela inicial para escolher a tempestade.
- Cabos entre os postes, que arrebentam.

### Fase 5: otimização e fechamento do MVP

- Medir e cortar: custo do solver, do raymarch, das sombras e da física; teto de 16,6 ms no `high`.
- Escolha automática do preset pela GPU; qualidade degradando sem travar.
- Exportação para Windows, README com imagens novas, lista do que ficou de fora.

## Depois do MVP: destruição mais fina (o "engine de destruição")

1. **Fratura Voronoi pré-calculada** para alvenaria (chaminé, muro): Blender Cell Fracture → glTF, ou o
   addon `robertvaradan/voronoishatter` (MIT). Ver [pesquisa/06](pesquisa/06-destruicao-e-corpos-rigidos.md).
2. **Tensão propagada no grafo de suporte.** Hoje a carga é local por peça. O solver de tensão do
   NVIDIA Blast distribui a carga pelo caminho até o chão: paredes de baixo sentiriam o telhado puxando.
3. **Quebra mais fina**: segundo nível para as tábuas, enfeites repartidos entre os pedaços, furo de
   míssil na parede em vez de soltar o painel, dano de impacto em árvore, poste e carro.
4. **Árvore solta com aerodinâmica própria** (copa porosa que deita no chão em vez de rolar 100 m).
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

## Imagem e som

- Modelos melhores de carro e de móveis (Blender ou TextureCraft): continuam caixas de cor lisa. As
  casas e as árvores ganharam materiais e malhas procedurais na fase 2; texturas PBR de arquivo
  (MaterialCraft) só se o procedural não bastar.
- Chuva e granizo, relâmpago com raio visível, cabos entre os postes, grama 3D deitando com o vento.
- Som: rugido do tornado por distância, madeira quebrando, sirene (SoundCraft). Não existe áudio ainda.
- Sombra do funil acima da caixa da simulação (a de dentro da caixa já chega ao chão desde a fase 2).
- Painel de ajustes ao vivo (`TUNABLES` já estão declarados em `WindSim` e `WindVolumeEffect`).

## Ciência a conferir

Itens marcados como "não confirmado" na pesquisa que mereciam leitura da fonte original:

- Fórmulas de Baker & Sterling (2017): o PDF não abriu; a forma usada fecha a continuidade, mas a
  constante de $V$ e o termo de pressão são de memória.
- Coeficientes de autorrotação de placa (Tachikawa 1983; Holmes 2004) e os de início de voo de Wills (2002).
- Raio do núcleo e translação típicos por classe EF: hoje são estimativa.
- $k_{vent}$ (fração do déficit de pressão que carrega a casa): há modelos de vazamento publicados.
