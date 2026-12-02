# 08 — Modelos 3D de árvore prontos: o que existe, o que baixar e como adaptar

> Pesquisa feita em 02/12/2026. Pedido do dono: árvore com **folhas que se soltam** e **tronco/galhos que quebram**, partindo de um modelo pronto (adaptar, não criar do zero).
> Nada foi baixado nem instalado. Só foram lidas páginas, APIs públicas (Sketchfab, Poly Haven, Blender Extensions, ambientCG, GitHub) e vistas as imagens de prévia.
>
> **Marcas de procedência** (mesmas do doc 07):
>
> - **[V]** = vi a imagem de prévia (miniatura do Sketchfab), descrita por mim.
> - **[L]** = li na página ou na API da fonte (número, licença, tamanho, texto).
> - **[C]** = conhecimento prévio meu, não reconferido agora. Tratar como hipótese.
> - **[I]** = inferência ou estimativa minha.
>
> Contagem de triângulos do Sketchfab: campo `faceCount` do arquivo glb convertido (é a contagem de triângulos) [L].
> Tamanhos em MB = 10⁶ bytes, do campo `size` da API [L].

## 0. Restrições do projeto (lidas no código)

- `TreeBuilder` (`scripts/world/tree_builder.gd`) gera 4 espécies × 3 variantes, no tamanho nominal **H = 10 m, R = 3 m**, base na origem; o vilarejo escala o `MeshInstance3D`. Duas superfícies: **0 = casca** (`bark.gdshader`), **1 = folhagem** (`tree.gdshader`). API usada por fora: `mesh()`, `trunk_at()`, `stump_mesh()`, `triangle_count()`, `Species`, `H`, `R`, `VARIANTS` (usada em `village.gd`, `fracture.gd` e `tools/run_tests.gd`).
- Canais do balanço (`shaders/spatial/inc/tree_sway.gdshaderinc`):

  | Canal | Significado | Como o shader usa |
  |---|---|---|
  | `UV2.x` | altura relativa, 0 no chão e 1 no topo (`y / H`) | a árvore verga com `UV2.x²` |
  | `UV2.y` | `w1`: peso do galho de 1º nível (0 no tronco, sobe até 0,5 na ponta do galho e fica 0,5 daí para fora) | oscilação do galho de 1º nível e "penteado"; na casca, `v_limb > 0.004` = não é tronco (o toco descarta) |
  | `COLOR.r` | fase do galho de 1º nível (0..1) | semente do ruído do galho de 1º nível |
  | `COLOR.g` | `w2`: peso do galho de 2º nível e do tufo (0..~0,65) | oscilação de 2º nível; na folha, também o tremor |
  | `COLOR.b` | fase do galho de 2º nível | semente do ruído de 2º nível |
  | `COLOR.a` | sempre 1 | **livre** (proposta abaixo: número do galho principal) |
  | `UV` casca | x em volta do galho (0..1), y ao longo (m) | ruído procedural da casca (sem textura) |
  | `UV` folha | x = profundidade na copa (0 miolo, 1 casca), y = tom do tufo | escurece o miolo, varia a cor por tufo |

- Quebra: `Fracture.snap_tree` desenha toco e copa **com a mesma malha**, cortada no shader da casca pelo uniform de instância `trunk_cut` (altura nominal do corte e lado). Precisa de `trunk_at(species, variant, y)` → centro e raio do tronco naquela altura.
- Galhos hoje: `DebrisManager._shed_branches` só emite partículas (`BurstParticles`, retângulo de cor lisa em `debris_draw.gdshader`) a partir de 26,8 m/s (pequenos) e 33,1 m/s (grandes: `Fracture.BRANCH_LARGE_WIND`).
- A árvore solta continua um `RigidBody3D` (caixa do tronco + esfera da copa). Malhas iguais são compartilhadas (o Godot instancia). Orçamento: ~3 mil triângulos por árvore no preset alto, 46 árvores com sombra.
- Blender 5.2 está em `D:\Program Files\Blender_5_2\client\blender.exe` [L, listagem da pasta]. O exportador glTF (`io_scene_gltf2`) vem junto em `addons_core` [L]. O **Sapling Tree Gen não vem mais com o Blender** (saiu na 4.2 e virou extensão; ver §4) [L].

## 1. Tabela comparativa

Legenda da coluna "Redistribuir no repo": ✅ pode (com as condições da licença) · ⚠️ pode, mas com ressalva · ❌ não serve.

| # | Candidato | Autor | Licença (campo da página) | Redistribuir no repo | Formatos | Download (glb) | Triângulos | Materiais / texturas | Rig / LOD / variações | Folhagem | Espécies | Visual |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | **Série "Tree It" do evolveduk** (Sketchfab): Oak, Elm, Pine, Juniper, Fir, Spruce, Beech, Birch… | evolveduk (Evolved Software, autor do próprio Tree It) [L/I] | "CC Attribution" = **CC BY 4.0** [L] | ✅ com atribuição | glb, gltf, usdz, "source" (zip do autor) [L] | Oak **7,3 MB** · Elm **4,5 MB** · Pine **4,9 MB** · Juniper **7,7 MB** · Fir 7,5 · Beech 7,5 · Birch 6,4 [L] | Oak 8 364 · Elm 4 512 · Pine 5 627 · Juniper 2 616 · Fir 4 455 · Beech 6 017 · Birch 7 413 [L] | 2 materiais (casca + folha); 4 a 6 texturas, **máx. 1024 px** [L] | sem ossos [L: `animationCount` 0; I: glb do Sketchfab não traz rig]; sem LOD no glb [I] (o Tree It tem LOD ajustável na exportação [L]); 1 árvore por modelo, mas ~10 espécies no mesmo estilo | **cartões com alpha** (folhas recortadas em quads), nítido na prévia [V] | carvalho, olmo, pinheiro, junípero (= cedro-vermelho, *Juniperus virginiana*, típico das Great Plains [C]), abeto, espruce, faia, bétula | [V] semi-realista, copa **rala e arejada** (vê-se o galho através), casca castanha clara com textura; o Elm é colunar, bom para álamo; o Juniper é colunar estreito. Coerentes entre si |
| 2 | **Oak tree** (Sketchfab) | massive-graphisme (greg-l) | **CC BY 4.0** [L] | ✅ com atribuição | glb, gltf, usdz, source | **13,3 MB** [L] | 7 112 [L] | 2 materiais; 5 texturas, **até 4096 px** [L] (reduzir para 1K) | sem ossos, sem LOD [L/I] | cartões com alpha, cachos de folhas escuras [V] | carvalho velho de copa larga | [V] o mais "carvalho de pradaria" de todos: tronco grosso com raízes aparentes, copa larga e baixa, galhos grossos visíveis. Avesso dos cartões escuro na prévia |
| 3 | **POPLAR TREE** e **POPLAR TREE 1** (Sketchfab) | T_i_a_D (Evseev Daniil) | **CC BY 4.0** [L] | ✅ com atribuição | glb, gltf, usdz, source | Poplar **65,9 MB** · Poplar 1 **12,0 MB** [L] | 5 762 · 2 967 [L] | 2 materiais; Poplar 1: 6 texturas até 2048 px [L] | sem ossos, sem LOD [L/I] | cartões com alpha [V] | álamo-lombardo (colunar) | [V] Poplar: colunar **denso**, bonito, mas 66 MB de textura. Poplar 1: ralo e desgrenhado, fraco |
| 4 | **Elm Trees FREE Low Poly** (Sketchfab) | Lady Lion Studios | **CC BY 4.0** [L] | ✅ com atribuição | glb, gltf, usdz, source | **12,4 MB** [L] | 15 702 para **3 árvores** (≈5,2 mil cada [I]) [L] | 8 materiais, 12 texturas até 2048 px [L]; difusas do ambientCG (CC0) [L] | sem ossos, sem LOD [L/I]; 3 variações | cartões com alpha (descrição: "png transparentes das folhas e galhos") [L] | olmo | [V] verde vivo, copa média, tronco fino e torto; mais "parque" que pradaria |
| 5 | **oak trees** (Sketchfab) | DJMaesen (bumstrum) | **CC BY 4.0** [L] | ✅ com atribuição | glb, gltf, usdz, source | **9,3 MB** [L] | 14 475 para 2 árvores [L] | 2 materiais, texturas 1K [L] | sem ossos [L] | cartões com alpha, "feito com Tree It" [L] | carvalho jovem | [V] copa amarelo-oliva, rala; prévia escura, difícil julgar |
| 6 | **EZ-Tree** (gerador) | Daniel Greenheck | **MIT** [L] (texturas de casca: ambientCG CC0; texturas de folha: MIT do projeto [L]) | ✅ (MIT: manter o aviso) | glb (pelo app web eztree.dev) ou código three.js [L] | glb: depende do preset [I: poucos MB] | preset `oak_medium` ≈ 6,5 mil (≈1,3 mil casca + ≈5,2 mil folha) [I, conta a partir do JSON do preset]; LOD1 ≈ 40%, LOD2 ≈ 20% [L] | 2 materiais (casca, folha); 11 cascas 1K; 4 folhas: ash, aspen, oak, pine [L] | sem ossos; **LOD embutido** (`generateLODs`) [L]; seed → variações infinitas; 15 presets: ash, aspen, oak, pine (S/M/L) e **bush 1–3** [L] | **quads cruzados** com alpha (`billboard: double`) [L] | freixo, álamo-tremedor, carvalho, pinheiro, arbusto | Não vi prévia [—]. A exportação junta todos os galhos numa malha só [L: dois meshes, `branches` e `leaves`] |
| 7 | **Poly Haven** (Jacaranda, Tree Small 02, Island Tree 01–03, Pine/Fir Sapling…) | Rob Tuytel, Rico Cilliers e outros | **CC0** [C: tudo no Poly Haven é CC0] | ✅ | gltf, blend, fbx, usd [L] | **≥ 46 MB** (Island Tree 02 a 1K) até 214 MB (Jacaranda 1K) [L] | 312 mil (Jacaranda) a 17 milhões (Pine Tree 01) [L, campo `polycount`] | casca/galho/folha separados, com `leaves_alpha` [L] | sem LOD; geometria por nós | folhas de verdade em geometria + alpha [L] | sem espécie americana; jacarandá, árvores africanas, pinheiro/abeto europeus | ❌ como malha (100× o orçamento). **Útil só como fonte CC0 de atlas de folha** |
| 8 | **free vegetation asset pack** (OpenGameArt) | rubberduck | **CC0** [L] | ✅ | zip **5,1 MB** [L] (formato interno não confirmado) | — | árvore com folhas 880 / 525 / 321 (3 LODs) [L] | texturas próprias [L] | **LODs** [L]; feito com o Sapling [L] | folhas do Sapling (cartões) [L/I] | genérica | Não vi prévia. Baixa resolução, 2015 [L] |
| 9 | **Stylized Nature MegaKit** | Quaternius | **CC0** [L] | ✅ | FBX, OBJ, Blend, glTF [L] | ? | baixo [C] | ? | ? | malha sólida estilizada [C] | 40 árvores [L] | ❌ estilo "Ghibli" [L], não combina com casas realistas |
| 10 | **Sapling Tree Gen 1.2.0** (gerador, extensão do Blender) | Brad Chamberlain (código novo; original de Andrew Hale e outros) | código **GPL-3.0-or-later** [L]; a árvore gerada é do usuário [C] | ✅ (só a saída vai para o repo) | o que o Blender exportar (glb) | extensão **170,5 KB** [L] | o que se configurar | materiais "Thin Wall" translúcidos [L]; sem textura de folha pronta [I] | **armature (osso por galho), exporta como malha com skin** [L]; vento com/sem ossos [L]; 29 presets [L] | quads de folha [L/C] | 29 presets (folhosas, coníferas, palmeiras, bambu, arbustos) [L] | Sem prévia vista. Ver §4 |

Descartados de saída: tudo marcado "Free Standard" ou "Standard" no Sketchfab (ex.: "Desert Shrubs" do mesmo evolveduk) porque a licença não é CC e não deixa claro se o arquivo pode ficar num repositório público [L: licença "Free Standard", "under basic restrictions"]; Megascans/Quixel e lojas pagas (não redistribuíveis); "Real Bush" (marblesstudio) porque a prévia é capim, não arbusto [V].

**Ressalva comum ao Sketchfab:** o botão de download exige conta gratuita e login; não há URL direta estável de arquivo (o link é assinado e expira) [L/C]. A URL que vai na lista é a da página; lá se escolhe "glTF Binary (.glb)".

## 2. Recomendação

### 2.1 O que usar em cada espécie

| Espécie no código | Modelo recomendado | Por quê | Variações (as 3 malhas) |
|---|---|---|---|
| `OAK` (carvalho) | **Oak tree — greg-l** (#2) | É o único com cara de carvalho de pradaria (bur oak): tronco curto e grosso, raízes aparentes, copa larga. 7,1 mil triângulos → reduzir para ~3,5 mil é viável porque a maior parte são cartões | variante 0 = greg-l; variante 1 = **Oak — evolveduk** (#1), mais rala; variante 2 = **Beech — evolveduk** (copa redonda, passa por olmo/bordo de longe) [I] |
| `POPLAR` (álamo) | **Elm tree — evolveduk** (#1) | Copa colunar alta [V], 4,5 mil triângulos, 4,5 MB, mesmo estilo dos outros | variante 1 = **Birch — evolveduk** (tronco claro; o choupo/cottonwood jovem tem casca clara [C]); variante 2 = o mesmo Elm espelhado/reescalado. Se quiser álamo-lombardo denso: **POPLAR TREE** (#3), mas são 66 MB |
| `CONIFER` | **Juniper — evolveduk** (#1) | É o cedro-vermelho do leste, a conífera dos quebra-ventos das Great Plains [C]; só 2,6 mil triângulos | variante 1 = **Pine Tree — evolveduk** (5,6 mil); variante 2 = **Fir tree — evolveduk** (4,5 mil) |
| `SHRUB` (arbusto) | **EZ-Tree, presets `bush_1`, `bush_2`, `bush_3`** (#6) | Nenhum arbusto CC0/CC-BY realista e leve apareceu nas buscas; o EZ-Tree tem 3 presets de arbusto, MIT, com LOD [L] | as 3 malhas = os 3 presets (ou um preset com 3 seeds) |

Por que essa combinação, e não um pacote único:

1. **A série do evolveduk é a espinha**: 10 espécies no mesmo estilo, mesmo autor, mesma licença (CC BY 4.0), texturas de 1K, 2,6 a 8,4 mil triângulos, cartões de folha com alpha. Feita no Tree It, cuja geometria é **galho a galho** (tubos por galho e cartões por folha) [C: é como o Tree It monta a árvore; "Edit each joint as well as break joints" está na página do programa [L]] — o que facilita separar tronco, galhos e folhas no Blender.
2. **O carvalho do greg-l** cobre o ponto fraco da série (o carvalho do evolveduk é ralo e "acácia" demais para a pradaria [V]).
3. **O EZ-Tree** preenche o arbusto e fica de reserva: se algum modelo não segmentar bem, gera-se a espécie no eztree.dev com a mesma ideia (MIT, LOD pronto).
4. Nada aqui é CC0. CC BY 4.0 permite copiar, modificar e redistribuir, inclusive comercialmente, **desde que se dê crédito, se indique a licença e se diga que houve modificação** [L: requisito da licença no Sketchfab: "Author must be credited. Commercial use is allowed."]. Isso vai num `assets/trees/LICENSES.md`.

### 2.2 Lista para aprovar (o que baixar)

Todos do Sketchfab exigem login com conta gratuita; escolher **glTF Binary (.glb)**. Tamanho = arquivo glb antes de reduzir.

| # | Arquivo a salvar (sugestão) | Página (URL) | Tamanho | Triângulos | Licença | Usado em |
|---|---|---|---|---|---|---|
| 1 | `oak_greg-l.glb` | https://sketchfab.com/3d-models/oak-tree-3dc59560f2d24345bdbe65c44636453b | 13,3 MB | 7 112 | CC BY 4.0 · crédito "massive-graphisme (greg-l)" | OAK v0 |
| 2 | `oak_evolveduk.glb` | https://sketchfab.com/3d-models/oak-tree-6468dd4d3eb240ef902b9057d9913606 | 7,3 MB | 8 364 | CC BY 4.0 · "evolveduk" | OAK v1 |
| 3 | `beech_evolveduk.glb` | https://sketchfab.com/3d-models/beech-tree-0983d8933531491f9be71c669e8a907b | 7,5 MB | 6 017 | CC BY 4.0 · "evolveduk" | OAK v2 |
| 4 | `elm_evolveduk.glb` | https://sketchfab.com/3d-models/elm-tree-f36443d3e59946bfa38b3f5cb90ea5fa | 4,5 MB | 4 512 | CC BY 4.0 · "evolveduk" | POPLAR v0, v2 |
| 5 | `birch_evolveduk.glb` | https://sketchfab.com/3d-models/birch-tree-aa842dffd9654d33b8b91170ce83c172 | 6,4 MB | 7 413 | CC BY 4.0 · "evolveduk" | POPLAR v1 |
| 6 | `juniper_evolveduk.glb` | https://sketchfab.com/3d-models/juniper-e74c7156984542c2a4cdf6ce8a0c8e96 | 7,7 MB | 2 616 | CC BY 4.0 · "evolveduk" | CONIFER v0 |
| 7 | `pine_evolveduk.glb` | https://sketchfab.com/3d-models/pine-tree-d45218a3fab349e5b1de040f29e7b6f9 | 4,9 MB | 5 627 | CC BY 4.0 · "evolveduk" | CONIFER v1 |
| 8 | `fir_evolveduk.glb` | https://sketchfab.com/3d-models/fir-tree-3f39aa5485e94477a36b435f7a1a8b54 | 7,5 MB | 4 455 | CC BY 4.0 · "evolveduk" | CONIFER v2 |
| 9 | `bush_1.glb`, `bush_2.glb`, `bush_3.glb` | exportar em https://eztree.dev (preset Bush 1/2/3 → Export GLB); código em https://github.com/dgreenheck/ez-tree | poucos MB cada [I, não medido] | não medido (estimativa: 2 a 6 mil) [I] | MIT (manter o aviso de copyright do `LICENSE`) | SHRUB v0–v2 |
| 10 (reserva) | `LeafSet010_1K-JPG.zip` (atlas de folhas CC0, para partícula se o atlas de um modelo não servir) | https://ambientcg.com/view?id=LeafSet010 | 3,9 MB | — | CC0 | partículas |

Total dos glb do Sketchfab: **≈ 63 MB** (1–8). Proposta: **os originais não entram no repositório** (ficam em `D:\Godot Global\_assets_src\trees\`, fora do git); entra só o glb processado (estimativa 0,3 a 1,5 MB por árvore com texturas 1K/512 [I]) e o `LICENSES.md` com autor, título, URL, licença e "modificado: segmentado, reduzido, recolorido".

Opcional, se o álamo colunar do Elm não agradar: `poplar_tiad.glb` — https://sketchfab.com/3d-models/poplar-tree-hight-texture-low-poly-model-ec7c1d301bbc43dca5fe5f0650148d13 — **65,9 MB**, 5 762 triângulos, CC BY 4.0, crédito "T_i_a_D (Evseev Daniil)".

## 3. Plano de adaptação

### 3.1 Decisão de arquitetura: **uma malha por árvore + máscaras por instância**, e não ossos

Três jeitos de quebrar galhos:

| Jeito | Prós | Contras |
|---|---|---|
| A. Ossos (`Skeleton3D`, malha com skin) | a árvore verga "de verdade" | cada árvore vira um esqueleto: 46 esqueletos, skin na GPU, sem instanciar a malha; o balanço já é feito no shader e é bom; arrancar um osso não separa a malha (precisa de outra malha para o pedaço que voa) |
| B. Uma malha por galho (nós separados no glb) | quebra trivial: reparenta o nó num `RigidBody3D` | 6 a 10 draw calls por árvore em vez de 2; balanço precisa de fase coerente entre nós |
| **C. Malha inteira + número do galho por vértice + uniform de instância que esconde galhos** (recomendado) | igual ao que o projeto já faz com o toco (`trunk_cut`): 2 draw calls por árvore, malha compartilhada; o galho que cai usa uma **malha só dele** (também compartilhada entre todas as árvores iguais) | precisa gerar as malhas de cada galho no Blender (é um `separate` a mais) |

A opção C mantém tudo o que o `CLAUDE.md` exige (malhas iguais instanciadas, árvore solta é um corpo rígido) e reaproveita o padrão do `trunk_cut`.

### 3.2 No Blender (script Python sem janela)

Comando (rodar **depois** de baixar e aprovar):

```
"D:\Program Files\Blender_5_2\client\blender.exe" -b --factory-startup -P tools/blender/prep_tree.py -- <entrada.glb> <saida.glb> <config.json>
```

`config.json` por modelo (escrito à mão depois de olhar o modelo uma vez): espécie, variante, altura do corte do tronco aceitável (faixa), número máximo de galhos principais, alvo de triângulos, quais texturas usar.

Passos do `prep_tree.py`:

1. **Importar e normalizar.** `bpy.ops.import_scene.gltf`; aplicar transformações; girar para Z para cima; escalar para **altura = 10 m** (o `H` nominal) com a base em z = 0 e o tronco centrado em x = y = 0. Guardar o raio de copa real (para conferir com `R = 3`; o vilarejo escala x/z separado de y, então copa mais larga só muda a proporção).
2. **Separar por material:** `separate(type='MATERIAL')` → objeto `bark` e objeto `leaves`. Se o modelo tiver um terceiro material (galhinhos em cartão, como no Lady Lion), vai junto com `leaves`.
3. **Segmentar a casca em peças.** `separate(type='LOOSE')` no `bark`. No Tree It cada galho tende a ser um tubo solto [C]; se vier soldado, cortar com `bisect` pelos planos dados no `config.json`. Classificar:
   - **tronco** = a peça que contém o vértice mais baixo (ou a maior em volume);
   - **galhos de 1º nível** = peças cuja base (vértice mais perto do tronco) está a menos de ~1,2× o raio do tronco do eixo dele; ficar com os **4 a 6 maiores** como "galhos principais" (`limb_0..5`); os demais de 1º nível entram no tronco/copa como "não quebráveis";
   - **2º nível e menores** = cada peça herda o galho principal mais próximo (KD-tree do `mathutils` sobre os vértices dos galhos principais).
4. **Eixo do tronco.** Fatiar o tronco a cada 0,5 m de altura: centro = média dos vértices da fatia, raio = distância média ao centro. Isso substitui o `{pts, radii}` que `trunk_at()` usa hoje. Também o **eixo de cada galho principal** (ponto de inserção, direção, comprimento, raio na base) e o **volume** (para a massa: 850 kg/m³, a mesma `STEM_DENSITY` de `fracture.gd`).
5. **Cartões de folha.** `separate(type='LOOSE')` no `leaves` dá um cartão por peça (no Tree It, quads ou pares de quads [C]). Para cada cartão: centro, galho principal mais próximo (o do vértice de casca mais perto), e um **número aleatório fixo** `r ∈ [0,1)` (semente = índice do cartão). Juntar de novo.
6. **Pintar os canais** (mesmo significado de hoje, para o `tree_sway.gdshaderinc` funcionar sem mudança):

   | Atributo glTF | Godot | Valor |
   |---|---|---|
   | `TEXCOORD_0` | `UV` | o UV original do modelo (casca e atlas da folha) |
   | `TEXCOORD_1` | `UV2` | x = z / 10 · y = `w1`: 0 no tronco; ao longo do galho principal, `0,5 × (distância desde a inserção / comprimento)`, saturando em 0,5; cartões e galhos menores = 0,5 |
   | `COLOR_0` | `COLOR` | r = fase do galho principal (aleatória por galho) · g = `w2` (0 no tronco e no galho principal; 0→0,5 ao longo dos galhos de 2º nível; 0,5 a 0,65 nos cartões) · b = fase do galho de 2º nível (aleatória por peça) · **a = (número do galho principal + 1) / 16**, e 0 no tronco |
   | `TEXCOORD_2` | `CUSTOM0` (a confirmar, ver riscos) | só na folha: x = profundidade na copa (distância do centro da copa / raio, 0..1) · y = `r` do cartão |

   A extensão **Tree Wind Paint** (GPL, 90 KB, Blender 4.5+) faz algo parecido automaticamente (detecta tronco, galhos e folhas e pinta R = tremor, G = fase do galho, B = flexão) [L], mas no padrão do motor UNIGINE, não no nosso; o script próprio é mais simples de manter. Fica como referência, não como dependência.
7. **Reduzir ao orçamento** (alvo do preset alto: ~3 000 triângulos; até ~3 500 no carvalho):
   - casca: modificador `Decimate` (collapse) só nos galhos finos; tronco e galhos principais com no máximo 8 lados (como hoje);
   - folha: **apagar cartões** (os de `r` mais alto), e aumentar os que ficam por `1/√fração` em volta do próprio centro, para a copa não ficar mais rala. Ex.: o Oak do greg-l tem 7,1 mil triângulos; se ~6 mil forem de cartão [I], manter 40% dos cartões → ~2,4 mil + ~0,8 mil de casca.
   - texturas: reduzir para **1024 px** (casca) e **1024 px** (atlas de folha), com o alpha da folha no canal A do albedo (PNG).
8. **LOD.** Exportar também `tree_lod1` (25% dos cartões, aumentados; casca com 5 lados). No Godot, a geração automática de LOD da importação estraga cartão com alpha [C]; usar `visibility_range` em dois `MeshInstance3D` ou trocar a malha por distância.
9. **Peças que voam.** Para cada galho principal `limb_i`: um objeto com só a casca e os cartões dele, na posição original (origem no ponto de inserção). Para o toco: não precisa de malha nova (o corte no shader continua).
10. **Exportar** `bpy.ops.export_scene.gltf(export_format='GLB', export_extras=True, export_vertex_color='ACTIVE' (ou o nome que a versão 5.2 usar), export_attributes=True, export_apply=True)` com os nós: `tree`, `tree_lod1`, `limb_0..N`. Metadados (eixo do tronco, eixos/massas dos galhos, raio de copa, triângulos) vão em **um JSON ao lado** (`oak_0.json`), que é o caminho que não depende do importador do Godot ler `extras` [C: o Godot 4 importa `extras` como metadado, mas não reconferi na 4.8].
11. **Prévia.** Renderizar uma imagem (Workbench, 512 px, frente e topo) com as peças coloridas por galho, para conferir a segmentação antes de levar ao Godot.

### 3.3 No Godot

1. **Arquivos:** `assets/trees/<espécie>_<variante>.glb` + `.json` + `LICENSES.md`. Reimportar (`--headless --import`). Na importação: desligar "Generate LODs" e "Create Shadow Meshes" automáticos nesses glb [C: opções do importador de cena].
2. **`TreeBuilder` passa a carregar**, mantendo a mesma API pública:
   - `mesh(species, variant)`: se existir o glb, carrega a cena, pega o `ArrayMesh` do nó `tree`, garante a ordem **superfície 0 = casca, 1 = folha** (reordena se preciso) e guarda no `_cache`. Se não existir, cai no gerador atual (os testes sem GPU e quem não baixou os modelos continuam funcionando).
   - `trunk_at()`: lê o eixo do JSON (mesma forma `{pts, radii}` de hoje).
   - `stump_mesh()`: igual a hoje (só a superfície 0).
   - novos: `limb_mesh(species, variant, i)`, `limbs(species, variant)` → lista com inserção, direção, comprimento, massa.
   - Se o `CUSTOM0` não vier do glTF, calcular profundidade e `r` do cartão aqui mesmo, ao montar o `ArrayMesh`, a partir das posições (cartões = triângulos que compartilham vértices) e regravar com `Mesh.ARRAY_CUSTOM0` (formato `RG_FLOAT`).
3. **Shaders.**
   - `tree_sway.gdshaderinc`: **sem mudança** (os canais têm o mesmo significado).
   - `bark.gdshader`: trocar o ruído procedural por `sampler2D bark_albedo` (+ normal) do modelo, mantendo `bark_tint` como multiplicador, `trunk_cut` e o descarte do toco (`v_limb > 0.004` continua valendo porque `UV2.y = 0` só no tronco). Acrescentar `instance uniform float limbs_gone` (máscara de bits em float; até 16 galhos) e descartar o vértice/fragmento cujo `COLOR.a` aponta para um galho já caído: `int id = int(round(COLOR.a * 16.0)) - 1; if (id >= 0 && (int(limbs_gone) >> id & 1) == 1) discard;` (ou mandar o vértice para NaN no `vertex()`, mais barato).
   - `tree.gdshader`: o recorte por ruído dá lugar ao **atlas com alpha** (`ALPHA_SCISSOR_THRESHOLD` ou `discard` pelo alpha da textura); `v_leaf` passa a vir de `CUSTOM0` em vez de `UV`; mesmo descarte por `limbs_gone`; e **raleamento**: `instance uniform float leaf_loss` (0 = copa cheia, 1 = pelada), descarta o cartão se `CUSTOM0.y < leaf_loss`. Como `r` é fixo por cartão, a copa perde cartões inteiros, de forma estável, sem cintilar.
   - Índices de `instance_index`: hoje 0 = `bark_tint`, 1 = `leaf_tint`, 2 = `leaf_size`, 3 = `trunk_cut`; novos: 4 = `limbs_gone`, 5 = `leaf_loss` (as duas superfícies dividem a tabela).
4. **Toco** (`Fracture.snap_tree`): continua igual; só passa a usar o eixo do JSON. As lascas (`splinter_mesh`) ficam.
5. **Folhas que se soltam** (`DebrisManager._shed_branches`, ≥ 26,8 m/s):
   - por árvore, `leaf_loss += taxa × dt`, com `taxa` crescendo de 0 em 26,8 m/s até o máximo em ~50 m/s [I: a calibrar; a escala EF diz que a desfolha completa vem com o dano a árvores grandes]; aplicar `set_instance_shader_parameter("leaf_loss", ...)`;
   - emitir no `BurstParticles` um número de partículas **proporcional aos cartões que sumiram** nesse quadro (`Δleaf_loss × nº de cartões × folhas por cartão`), nascendo em pontos sorteados dentro da copa;
   - um segundo `BurstParticles` só de folhas com um `leaf_draw.gdshader`: igual ao `debris_draw`, mas amostra **o atlas de folha do modelo** com alpha scissor e escolhe a célula do atlas pelo índice da partícula (`INSTANCE_ID` ou `INSTANCE_CUSTOM`). As partículas já seguem o vento da simulação (`debris.gdshader`).
6. **Galhos principais saindo** (≥ 33,1 m/s, `Fracture.BRANCH_LARGE_WIND`):
   - sortear um galho ainda preso (`limbs_gone` sem o bit), com chance crescendo com a velocidade (mesma curva de hoje);
   - ligar o bit em `limbs_gone` da árvore; criar um `RigidBody3D` com `MeshInstance3D(limb_mesh)` (mesma malha para todas as árvores iguais), caixa de colisão do comprimento × 2 raios do galho, massa do JSON; posição = transformação da árvore × ponto de inserção; velocidade inicial = vento × 0,3 [I];
   - registrar como `Piece` (`Kind.TREE` ou um `Kind.BRANCH` novo) no `DebrisManager`, para o vento empurrar com o arrasto de copa porosa (`Aero.free_tree_cn`) e virar míssil se acertar casa;
   - subtrair a massa do galho da árvore (como `snap_tree` faz com o toco) e reduzir a área de copa (`piece.area`) proporcionalmente.
7. **Árvore inteira solta** (desenraizada ou partida): não muda. A copa que voa leva `limbs_gone` e `leaf_loss` junto (são da mesma instância).
8. **Testes** (`tools/run_tests.gd`): acrescentar verificações de que (a) a soma das massas dos galhos + toco + resto = massa da árvore; (b) cada malha importada tem ≤ 3 500 triângulos no preset alto (`TreeBuilder.triangle_count`); (c) `trunk_at()` do glb devolve raio dentro de ±30% do raio da colisão (`trunk_r`). O teste atual que usa `TreeBuilder.mesh(POPLAR, 0)` continua passando pelo caminho de reserva se os glb não existirem.

### 3.4 Estimativa de trabalho

| Etapa | Dias [I] |
|---|---|
| `prep_tree.py` (passos 1–11) e prévia | 2 |
| Ajustar o `config.json` e conferir 11 modelos (8 do Sketchfab + 3 arbustos) | 1,5 |
| `TreeBuilder` carregando glb + JSON, reserva procedural, `CUSTOM0` | 1 |
| Shaders (casca com textura, folha com atlas, `limbs_gone`, `leaf_loss`) | 1 |
| Galhos como corpos rígidos + partículas de folha com atlas | 1,5 |
| Calibrar taxa de desfolha, medir fps (`--profile`), testes | 1 |
| **Total** | **≈ 8 dias** |

### 3.5 Riscos

1. **Segmentação**: se o glb convertido pelo Sketchfab vier com tudo soldado numa malha (vértices fundidos entre galho e tronco), o `separate LOOSE` não separa e os cortes viram planos manuais por modelo (mais 0,5 dia por modelo) [I]. Mitigação: o "source" (zip do autor, 13 a 20 MB) pode ter o OBJ/FBX original do Tree It, com peças separadas [I].
2. **Custo de folha com alpha**: cartão com `discard` desliga o early-Z e pesa na sombra (a passada de sombra também amostra o alpha). 46 árvores × ~1 000 cartões: medir com `--profile` antes de fechar; se pesar, usar o LOD1 na sombra (`cast_shadow` só no LOD baixo) [I].
3. **`TEXCOORD_2` → `CUSTOM0`**: não confirmei que o importador glTF do Godot 4.8 leva o terceiro UV para `CUSTOM0` [C]. A reserva é calcular no GDScript (§3.3, passo 2).
4. **Cor de vértice**: o exportador glTF do Blender 5.x mudou opções de cor de vértice entre versões [C]; conferir no primeiro glb que `COLOR_0` chegou (ler o `ArrayMesh` no Godot e imprimir).
5. **Estilo**: as árvores do Tree It são **ralas** [V]; com o raleamento pelo vento ficam peladas cedo. Pode ser preciso aumentar os cartões no passo 7 em vez de só manter a cobertura.
6. **Atlas escuro no avesso** (greg-l) [V]: o `light()` atual (luz que atravessa a folha) resolve parte; conferir.
7. **Licença**: CC BY 4.0 exige crédito visível (créditos do HUD/README + `LICENSES.md`) e aviso de modificação. Não misturar com nada "Free Standard".
8. **Escala não uniforme**: o vilarejo escala x/z pela copa e y pela altura; cartões ficam esticados em árvores muito altas e estreitas. Limitar a razão de escala a ~1,3 [I].

## 4. Alternativa: gerar com o Sapling Tree Gen (gerador pronto do Blender)

Se nenhum modelo segmentar bem, o Sapling gera a árvore já com a hierarquia conhecida:

- **O que é** [L]: extensão oficial "Sapling Tree Gen" **1.2.0** (21/11/2026), código novo que substitui o add-on que vinha com o Blender até a 4.1; requer **Blender 5.2**; 170,5 KB; GPL-3.0-or-later; 29 presets (folhosas, coníferas, palmeiras, bambu, arbustos), parte deles vinda do tree-gen de Charlie Hewitt; **armature rig que exporta como malha com skin**; vento com ou sem ossos; folhas e flores com material translúcido; poda por envelope. Instala por *Get Extensions* ou "Install from Disk" (precisa de aprovação, não foi instalado). Página: https://extensions.blender.org/add-ons/sapling-tree-gen/ · arquivo: https://extensions.blender.org/download/sha256:3c334e52a52a40a35a4ee768a70cad7569e3ca1323c0b787092057e39a8d6ecd/add-on-sapling-tree-gen-v1.2.0.zip
- **Avaliações antigas** reclamam de erro de animação na 5.2.1 (versão 0.3.7 do add-on) [L]; a 1.2.0 diz ser código novo, não testei.
- **O que se ganha**: hierarquia exata (o osso ou a curva de cada galho dá o número do galho e a fase sem adivinhar); controle total da contagem de triângulos e do número de galhos principais; saída sem licença de terceiros (a GPL é do código do gerador, não da árvore gerada [C]); variações infinitas por seed.
- **O que se perde**: o visual depende de bons parâmetros e de **textura de folha própria** (o Sapling não traz atlas de folha [I]; usar `LeafSet010` do ambientCG, CC0); mais tempo de ajuste por espécie (≈ 0,5 a 1 dia cada [I]); os presets são de espécies "genéricas" (Weber & Penn [C]).
- **Uso no plano**: o mesmo `prep_tree.py` serve, trocando os passos 3 e 5 (segmentação e atribuição dos cartões) por leitura direta das curvas/ossos do Sapling. Não usar o rig em si no Godot (pela razão da §3.1); usar os ossos só para pintar os canais e separar os galhos.
- Outras opções do mesmo tipo vistas: **Modular Tree 5.6.0** (GPL, ~4 MB, por nós, exporta "pivot painter textures") [L]; **EZ-Tree** (#6) no navegador, que já está na recomendação para os arbustos; **Tree It** (programa grátis do Windows, proprietário, exporta OBJ/FBX/X/DBO com LOD e "quebra de juntas" [L]) — a licença do que se exporta só aparece em fóruns, não no site oficial [L], por isso fica atrás do Sapling e do EZ-Tree.

## 5. Fontes

- Sketchfab, API de modelos e licenças (contagens, tamanhos, licença, data): https://api.sketchfab.com/v3/search · https://api.sketchfab.com/v3/licenses
- Oak tree (greg-l): https://sketchfab.com/3d-models/oak-tree-3dc59560f2d24345bdbe65c44636453b
- evolveduk (lista de modelos): https://sketchfab.com/evolveduk — Oak https://sketchfab.com/3d-models/oak-tree-6468dd4d3eb240ef902b9057d9913606 · Elm https://sketchfab.com/3d-models/elm-tree-f36443d3e59946bfa38b3f5cb90ea5fa · Pine https://sketchfab.com/3d-models/pine-tree-d45218a3fab349e5b1de040f29e7b6f9 · Juniper https://sketchfab.com/3d-models/juniper-e74c7156984542c2a4cdf6ce8a0c8e96 · Fir https://sketchfab.com/3d-models/fir-tree-3f39aa5485e94477a36b435f7a1a8b54 · Beech https://sketchfab.com/3d-models/beech-tree-0983d8933531491f9be71c669e8a907b · Birch https://sketchfab.com/3d-models/birch-tree-aa842dffd9654d33b8b91170ce83c172 · Spruce https://sketchfab.com/3d-models/spruce-a50a5df3164246a5af97992cec33a143
- POPLAR TREE (T_i_a_D): https://sketchfab.com/3d-models/poplar-tree-hight-texture-low-poly-model-ec7c1d301bbc43dca5fe5f0650148d13 · POPLAR TREE 1: https://sketchfab.com/3d-models/poplar-tree-1-hight-texture-low-poly-model-efe675c4ebc843bfa7a5cf1f1ae2f0eb
- Elm Trees FREE Low Poly (Lady Lion Studios): https://sketchfab.com/3d-models/elm-trees-free-low-poly-352c29c013434d6585e74332699310e2
- oak trees (DJMaesen): https://sketchfab.com/3d-models/oak-trees-d841c3bcc5324daebee50f45619e05fc
- EZ-Tree: https://github.com/dgreenheck/ez-tree (README, `src/lib/presets/*.json`, `src/lib/tree.js`, `src/app/public/textures/LICENSE.md`) · app: https://eztree.dev · npm `@dgreenheck/ez-tree` 1.1.0 (MIT)
- Poly Haven API (modelos de árvore e arquivos): https://api.polyhaven.com/assets?t=models&c=trees · ex.: https://api.polyhaven.com/files/jacaranda_tree
- OpenGameArt, free vegetation asset pack (rubberduck, CC0): https://opengameart.org/node/33593
- Quaternius, Stylized Nature MegaKit (CC0): https://quaternius.com/packs/stylizednaturemegakit.html
- Blender Extensions (API e páginas): https://extensions.blender.org/add-ons/sapling-tree-gen/ · https://extensions.blender.org/add-ons/tree-wind-paint/ · https://extensions.blender.org/add-ons/modular-tree/
- Manual antigo do Sapling (armature, folhas): https://docs.blender.org/manual/en/4.1/addons/add_curve/sapling.html
- Tree It (Evolved Software): http://www.evolved-software.com/treeit/treeit · notícia: https://www.cgchannel.com/2018/01/download-free-tree-generation-tool-tree-it/
- ambientCG LeafSet010 (CC0): https://ambientcg.com/view?id=LeafSet010
- Godot, tutorial "Making trees" (balanço por cor de vértice): https://docs.godotengine.org/en/latest/tutorials/shaders/making_trees.html
