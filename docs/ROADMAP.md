# Roadmap

Estado em 01/12/2026: primeira versão jogável. O que já existe está em [FISICA.md](FISICA.md).

## Feito

- Campo de vento na GPU: modelo analítico + solver euleriano relaxado, obstáculos por mapa de alturas.
- Funil de condensação físico, poeira, camada de nuvem, raymarch volumétrico com sombra.
- Vilarejo procedural: casas em painéis com falha progressiva, galpões, árvores, cercas, postes,
  carros, móveis e objetos soltos.
- Aerodinâmica de corpo rígido (placa, autorrotação, Magnus, decolagem) e partículas no mesmo vento.
- Modo furacão (vento reto), presets EF0–EF5 autocalibrados, tornado dirigível.
- 45 verificações sem GPU + autoteste da GPU.

## Fases até o MVP

A fase 1 é o que está em "Feito". O MVP é a fase 5 fechada: um executável que alguém abre, escolhe a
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

### Fase 3: destruição fina

- Painel solto quebra em tábuas ao bater com força (pré-fraturado, trocado na hora), soltando lascas.
- Árvore quebra no tronco (o toco fica) além de desenraizar; galhos saem antes.
- Detrito rápido danifica o que ainda está preso (o "míssil de vento").
- Vidro das janelas estilhaça antes de a parede cair.
- Verificações novas em `tools/run_tests.gd` para cada regra de quebra.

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

1. **Peças que quebram ao bater.** Hoje um painel solto fica inteiro para sempre. Passo seguinte:
   ao colidir acima de um impulso limite, trocar o painel por 3 a 6 tábuas (pré-fraturadas na criação,
   escondidas até a hora) e soltar lascas como partículas. Sinal de contato do Jolt: `contact_monitor`
   só nas peças soltas e rápidas, para não pagar em todas.
2. **Fratura Voronoi pré-calculada** para alvenaria (chaminé, muro): Blender Cell Fracture → glTF, ou o
   addon `robertvaradan/voronoishatter` (MIT). Ver [pesquisa/06](pesquisa/06-destruicao-e-corpos-rigidos.md).
3. **Tensão propagada no grafo de suporte.** Hoje a carga é local por peça. O solver de tensão do
   NVIDIA Blast distribui a carga pelo caminho até o chão: paredes de baixo sentiriam o telhado puxando.
4. **Árvores que quebram no tronco** (toco fica, copa voa) além de desenraizar; galhos soltos antes disso.
5. **Míssil de vento**: dano por impacto de detrito em peça presa (a tábua de 6,8 kg a 45 m/s do
   ensaio de abrigo). Hoje detrito só empurra por colisão, não quebra o que está preso.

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
