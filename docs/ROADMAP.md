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

## Próximo: destruição mais fina (o "engine de destruição")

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

- Texturas PBR para chão, madeira, telha e asfalto (MaterialCraft) e modelos melhores de casa, carro e
  árvore (Blender ou TextureCraft). Hoje é tudo caixa com cor lisa.
- Chuva e granizo, relâmpago com raio visível, cabos entre os postes, grama 3D deitando com o vento.
- Som: rugido do tornado por distância, madeira quebrando, sirene (SoundCraft). Não existe áudio ainda.
- Sombra do funil sobre o chão (hoje o volume não projeta sombra na cena).
- Painel de ajustes ao vivo (`TUNABLES` já estão declarados em `WindSim` e `WindVolumeEffect`).

## Ciência a conferir

Itens marcados como "não confirmado" na pesquisa que mereciam leitura da fonte original:

- Fórmulas de Baker & Sterling (2017): o PDF não abriu; a forma usada fecha a continuidade, mas a
  constante de $V$ e o termo de pressão são de memória.
- Coeficientes de autorrotação de placa (Tachikawa 1983; Holmes 2004) e os de início de voo de Wills (2002).
- Raio do núcleo e translação típicos por classe EF: hoje são estimativa.
- $k_{vent}$ (fração do déficit de pressão que carrega a casa): há modelos de vazamento publicados.
