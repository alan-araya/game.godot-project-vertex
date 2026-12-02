# Origem dos assets e do código reaproveitado

| Item | Origem | Licença |
|---|---|---|
| `scripts/core/gpu_kit.gd`, `scripts/core/noise_field.gd`, `scripts/scene/orbit_camera.gd` | Project Dracarys (`D:\Godot Global\GodotFireDemo`), do mesmo autor; a câmera foi adaptada à escala do vilarejo | do autor |
| `shaders/compute/noise_gen.comp`, `clear2d.comp`, `clear3d.comp` | Project Dracarys | do autor |
| Kernels de pressão (`wind_divergence`, `wind_jacobi`, `wind_project`) e estrutura do raymarch (`volume_*`) | adaptados do Project Dracarys | do autor |
| `icon.svg` | ícone padrão do Godot | CC0 |
| Geometria do vilarejo, materiais, céu | gerados em código (`scripts/world/village.gd`, `scripts/scene/world_env.gd`) | do projeto |
| Árvores: modelos prontos (`assets/trees/*.glb`, `.json`, texturas e `leaf_sprites.png`) | **modificados** de dois modelos do Sketchfab (abaixo) por `tools/blender/prep_tree.py`: normalizados, segmentados em tronco, galhos principais e cartões de folha, casca reduzida (Decimate), copa reposicionada por variação (carvalho, álamo e arbusto saem do mesmo carvalho; a conífera, do junípero com a folhagem copiada), canais de balanço gravados, texturas reduzidas a 1024² e 512², sprites de folha recortados dos atlas | CC BY 4.0 (créditos abaixo e em `assets/trees/LICENSES.md`) |
| Árvores procedurais (reserva quando `assets/trees` falta; balanço dos dois tipos) | geradas em código (`scripts/world/tree_builder.gd`, `shaders/spatial/tree.gdshader`, `bark.gdshader`, `tree_bark.gdshader`, `tree_leaf.gdshader`, `inc/tree_sway.gdshaderinc`) | do projeto |
| Materiais procedurais (ripas, telha, concreto, tijolo, madeira, janela, chão) e céu de tempestade | shaders do projeto (`shaders/spatial/*.gdshader`, `shaders/sky/storm_sky.gdshader`); usam só a textura de ruído gerada na partida | do projeto |
| Imagens em `docs/media/` | capturas do próprio simulador | do projeto |
| Áudio em `assets/audio/*.wav` (20 arquivos: rugido e ronco do tornado, vento, chuva, trovão, madeira, pancada, vidro, granizo) | sintetizado por `tools/gen_audio.py` (Python + NumPy: ruído moldado no domínio da frequência e senoides amortecidas, semente fixa); nenhuma gravação nem amostra de terceiros | do projeto |
| Chuva, granizo, raio, cabos | gerados em código (`scripts/fx/rain.gd` e os riscos em `shaders/compute/volume_composite.comp`, `lightning_bolt.gd`, `scripts/world/power_lines.gd` e os shaders `bolt`, `cable`); nenhuma textura | do projeto |
| Carro (malha de sedã), enfeites de móveis, lixeiras e fardos | gerados em código (`scripts/world/car_builder.gd`, `Village._furnish`); desenhados com `paint.gdshader` e `wood.gdshader` | do projeto |
| Atlas dos detritos leves (`assets/textures/debris_atlas.png`: folhas verdes e secas, raminho de agulha, lascas e tábuas, gravetos, casca, telha asfáltica, revestimento pintado, isolante, papel, plástico, cacos de vidro, torrões, palha, capim, cascalho, alvenaria) e a prévia `docs/media/sujeira-atlas.png` | gerados por `tools/gen_debris_atlas.py` (Python + Pillow + NumPy: polígonos, ruído de valor e sombreado simples, semente fixa por célula); nenhuma imagem de terceiros. As folhas das partículas deixaram de vir de `assets/trees/leaf_sprites.png` (que continua sendo gerado pelo `prep_tree.py`, mas não é mais usado) | do projeto |
| Kernel de pressão `wind_sor.comp` (SOR vermelho-preto, fase 5) e qualidade automática (`scripts/core/auto_quality.gd`) | escritos para o projeto | do projeto |

Para refazer o áudio: `python tools/gen_audio.py` (grava os `.wav` e imprime pico, RMS e espectro de
cada um) e depois `godot --path . --headless --import`. Os `.wav.import` dos cinco laços trazem
`edit/loop_mode=2` e `compress/mode=0`: não apague.

## Modelos de terceiros (CC BY 4.0)

Os originais ficam fora do repositório (`art_source/trees/`, no `.gitignore`); só os arquivos
processados entram, em `assets/trees/`. Licença: Creative Commons Attribution 4.0
(http://creativecommons.org/licenses/by/4.0/): pode copiar, modificar e redistribuir, inclusive
comercialmente, dando o crédito, indicando a licença e dizendo que houve modificação.

| Modelo | Autor | Página | Usado em |
|---|---|---|---|
| "Oak tree" | massive-graphisme (https://sketchfab.com/massive-graphisme) | https://sketchfab.com/3d-models/oak-tree-3dc59560f2d24345bdbe65c44636453b | carvalho, álamo e arbusto (`oak_*`, `poplar_*`, `shrub_*`, `oak_bark.jpg`, `oak_leaf.png`, células 1 e 2 de `leaf_sprites.png`) |
| "Juniper" | evolveduk (https://sketchfab.com/evolveduk) | https://sketchfab.com/3d-models/juniper-e74c7156984542c2a4cdf6ce8a0c8e96 | conífera (`conifer_*`, `juniper_*`, célula 3 de `leaf_sprites.png`) |

Crédito pedido no `license.txt` de cada modelo (copiado como veio):

> This work is based on "Oak tree" (https://sketchfab.com/3d-models/oak-tree-3dc59560f2d24345bdbe65c44636453b) by massive-graphisme (https://sketchfab.com/massive-graphisme) licensed under CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)

> This work is based on "Juniper" (https://sketchfab.com/3d-models/juniper-e74c7156984542c2a4cdf6ce8a0c8e96) by evolveduk (https://sketchfab.com/evolveduk) licensed under CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)

**Modificações** (as duas obras): normalização de escala e origem; segmentação da casca em tronco,
galhos principais e galhos menores e dos cartões de folha por galho; redução da casca (Decimate,
29% no carvalho, 75% no junípero); deformação da copa e do tronco por variação; folhagem do
junípero copiada duas vezes, girada; atributos de vértice novos (balanço, número do galho, sorteio
do cartão); texturas reduzidas (casca 1024² e 512², folha 1024², normal 512²); recorte de sprites
de folha para partículas. Para refazer: `blender --background --factory-startup --python
tools/blender/prep_tree.py` (precisa dos originais em `art_source/trees/`).

Ao incluir outro asset de terceiros, registre nesta tabela a origem, a licença e a ferramenta usada.
