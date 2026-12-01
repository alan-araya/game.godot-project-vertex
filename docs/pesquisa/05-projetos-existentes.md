# 05 — Projetos existentes: bases, referências e o que aproveitar

> Pesquisa feita em 01/12/2026. Licença, linguagem, estrelas e data do último push foram lidos da API do GitHub nessa data. "Sem licença" significa que o repositório **não tem arquivo de licença detectado**: legalmente é "todos os direitos reservados" — dá para ler e aprender, não para copiar código.
>
> Regra do projeto: registrar em `ASSETS_LICENSES.md` (ou equivalente) tudo o que for efetivamente copiado ou adaptado.

## 1. Os que mais valem o tempo (resumo)

| # | Repositório | Licença | Por quê |
|---|---|---|---|
| 1 | [Marko534/godot-fluidsim-lbm](https://github.com/Marko534/godot-fluidsim-lbm) | MIT | Único exemplo encontrado de **vento 3D em compute no Godot 4** com a textura 3D consumida por shaders de material e de partículas **sem readback** |
| 2 | [geomerix/twisterforge](https://gitlab.inria.fr/geomerix/public/twisterforge) (GitLab Inria) | não verificada | Código de exemplo do **TwisterForge** (MIG 2024): tornado por filamento de vórtice + perfil analítico. É o desenho da nossa "camada A" |
| 3 | [robertvaradan/voronoishatter](https://github.com/robertvaradan/voronoishatter) | MIT | Fratura Voronoi no editor do Godot 4, gera fragmentos e corpos rígidos; ativo em 2026 |
| 4 | [NVIDIA-Omniverse/PhysX](https://github.com/NVIDIA-Omniverse/PhysX) (pasta `blast/`, Blast 5.0.6) | BSD-3-Clause | Implementação de referência do **grafo de suporte + solver de tensão**; ler `NvBlastExtStress` e portar a ideia |
| 5 | [godotengine/godot-demo-projects](https://github.com/godotengine/godot-demo-projects) | MIT | Demos oficiais: `compute/heightmap`, `compute/texture` (compute + `Texture2DRD`), `3d/particles`, `3d/physics_tests`, `3d/volumetric_fog` |

Menções honrosas: [Scrawk/GPU-GEMS-3D-Fluid-Simulation](https://github.com/Scrawk/GPU-GEMS-3D-Fluid-Simulation) (MIT, obstáculos em fluido 3D), [GarrettGunnell/Acerola-Compute](https://github.com/GarrettGunnell/Acerola-Compute) (MIT, organização de compute no Godot), [Jummit/godot-destruction-plugin](https://github.com/Jummit/godot-destruction-plugin) (MIT, fluxo Blender Cell Fracture → Godot).

## 2. Fluido e vento em Godot 4 com compute shader

| Projeto | Licença | Linguagem | Estado | O que é | O que aproveitar |
|---|---|---|---|---|---|
| [Marko534/godot-fluidsim-lbm](https://github.com/Marko534/godot-fluidsim-lbm) | MIT | GDScript + GLSL | push 09/2026, 5★ | **LBM D3Q19, colisão TRT, 64×32×64**, três shaders (`init`, `collide`, `stream`), *bounce-back* no terreno, saída em `Texture3D rgba32f` (xyz = velocidade, w = densidade) | Estrutura de pipeline `RenderingDevice`; como expor a textura 3D para `ShaderMaterial` e para shader de partículas; máscara de sólidos em SSBO. Serve de comparação caso se queira testar LBM contra o solver euleriano |
| [artishow-smoke/Smoke](https://github.com/artishow-smoke/Smoke) | **sem licença** | GLSL + GDScript + relatório Typst | push 04/2026 | Projeto acadêmico: fumaça interativa com **LBM + raymarch** no Godot | Só leitura: o relatório (pasta `report/`) documenta as decisões de simulação e de iluminação |
| [Switchbreak/EulerianFluidSolver](https://github.com/Switchbreak/EulerianFluidSolver) | MIT | GDScript + GLSL | push 01/2025 | Fluido euleriano **2D** em compute (Gauss–Seidel), textura RGBA16F com velocidade, densidade e **obstáculos no canal alfa**; alimenta um `FogVolume` | Padrão "obstáculo no alfa" e "entidades desenham na textura para interagir"; ligação com `FogVolume` |
| [Jules5/godot-fluid-simulation](https://github.com/Jules5/godot-fluid-simulation) | MIT | GDScript | push 11/2025 | Fluido 2D em GPU | Exemplo mínimo |
| [Miotismon/mls-mpm-godot](https://github.com/Miotismon/mls-mpm-godot) | MIT | C# + GLSL | push 02/2026 | TCC: **MLS-MPM** com ~150 mil partículas em tempo real e render de fluido em espaço de tela via Compositor | Partículas em compute em escala de centenas de milhares; uso do Compositor para render customizado |
| 3D SPH Fluid Simulation ([Asset Library 5116](https://godotengine.org/asset-library/asset/5116)) | MIT (segundo a Asset Library) | GDScript + GLSL | 2026 | SPH 3D em compute | Busca de vizinhos em grade na GPU (útil para colisão partícula–partícula, se um dia precisar) |
| [KevinMichaelDaley/fluidsim-game](https://github.com/KevinMichaelDaley/fluidsim-game) | **sem licença** | GDScript + GLSL | 2025 | Fluido + "falling sand" em compute | Só leitura |
| [kiwijuice56/godot-fluid](https://github.com/kiwijuice56/godot-fluid) | **sem licença** | C++ (GDExtension) | 2025 | LBM em CPU | Só leitura |
| [HungryProton/godot_volumetric_smoke](https://github.com/HungryProton/godot_volumetric_smoke) | MIT | GDScript | 2023 | Fumaça volumétrica "estilo CS2" (preenchimento de voxels, sem Navier–Stokes) | Truques de render de volume com oclusão por geometria |

**Constatação:** não encontrei um solver **euleriano 3D com MAC + projeção de pressão** em compute para Godot 4 com licença aberta. O solver do projeto irmão é, até onde a busca alcançou, mais completo do que o que está público. Não há base pronta para copiar; há peças.

### Infraestrutura de compute e de volume no Godot

| Projeto | Licença | O que aproveitar |
|---|---|---|
| [godotengine/godot-demo-projects](https://github.com/godotengine/godot-demo-projects) | MIT | `compute/texture` (ondas em compute escrevendo em textura usada por material no **RenderingDevice principal**), `compute/heightmap`, `compute/post_shader` (`CompositorEffect`), `3d/particles`, `3d/volumetric_fog`, `3d/physics_tests` |
| [GarrettGunnell/Acerola-Compute](https://github.com/GarrettGunnell/Acerola-Compute) | MIT | Wrapper que compila vários kernels a partir de um arquivo, recarrega shader a quente e esconde o boilerplate de uniform sets |
| [DevPoodle/compute-shader-plus](https://github.com/DevPoodle/compute-shader-plus) | MIT | Plugin `ComputeHelper` (uniforms e pipelines); ativo em 11/2026 |
| [tessarakkt/godot4-oceanfft](https://github.com/tessarakkt/godot4-oceanfft) | MIT | Pipeline de compute encadeado (FFT) + **flutuação de corpos rígidos amostrando dados da GPU**: mesmo problema do nosso acoplamento vento → corpo |
| [Bonkahe/SunshineClouds2](https://github.com/Bonkahe/SunshineClouds2) | MIT | Nuvens volumétricas em `CompositorEffect` para Godot 4.4+: raymarch em resolução reduzida, reprojeção, integração com profundidade |
| [clayjohn/godot-volumetric-cloud-demo-v2](https://github.com/clayjohn/godot-volumetric-cloud-demo-v2) | licença não padronizada (conferir o arquivo) | Nuvens no shader de céu, com acumulação temporal; autor é o líder de render do Godot |
| [DevPrice/godot-slang](https://github.com/DevPrice/godot-slang) | MIT | Se o GLSL ficar grande demais: Slang (módulos, genéricos) para compute no Godot |

## 3. Fluido em GPU fora do Godot (para portar ideias)

| Projeto | Licença | Linguagem | O que aproveitar |
|---|---|---|---|
| [ProjectPhysX/FluidX3D](https://github.com/ProjectPhysX/FluidX3D) | **Proprietária, não comercial** (ver abaixo) | C++ / OpenCL | LBM de referência: D3Q19, 55 bytes por célula com FP16 + Esoteric-Pull, raymarch na própria memória da simulação, sólidos móveis, LES Smagorinsky |
| [Scrawk/GPU-GEMS-3D-Fluid-Simulation](https://github.com/Scrawk/GPU-GEMS-3D-Fluid-Simulation) | MIT | C# / HLSL (Unity) | Port direto do capítulo 30 do GPU Gems 3: **obstáculos**, Jacobi, empuxo, confinamento de vorticidade, em compute. HLSL → GLSL é quase mecânico |
| [keijiro/StableFluids](https://github.com/keijiro/StableFluids) | Unlicense | C# / HLSL (Unity) | Implementação mínima e limpa de Stable Fluids em GPU |
| [PavelDoGreat/WebGL-Fluid-Simulation](https://github.com/PavelDoGreat/WebGL-Fluid-Simulation) | MIT | JavaScript / GLSL | Shaders GLSL curtos e legíveis de advecção, divergência, Jacobi, gradiente, vorticidade (2D) |
| [SebLague/Fluid-Sim](https://github.com/SebLague/Fluid-Sim) | MIT | C# / HLSL (Unity) | SPH em compute com hash espacial e ordenação na GPU; raymarch de fluido |
| [AgrosAmad/CycloCore](https://github.com/AgrosAmad/CycloCore) | MPL-2.0 | Jupyter / Python | Núcleo do artigo *Cyclogenesis* (SIGGRAPH 2024): atmosfera de fundo, empuxo de vapor e nuvem, interação poeira–vento, equações de prognóstico de ciclone tropical em coordenadas cilíndricas |

**FluidX3D — atenção à licença** (texto do `LICENSE.md` lido em 01/12/2026): uso permitido apenas para pesquisa pública, educação ou uso pessoal. **Proíbe:** uso comercial (inclusive qualquer produto "cujo valor derive da funcionalidade do software ou de parte dele"), uso militar, e **treinar modelos de IA com o código-fonte**. Obriga a publicar o código alterado quando binários ou resultados forem publicados, e a citar os artigos. Para um jogo que pode vir a ser vendido: **não copiar, não portar trechos**. Usar apenas os artigos científicos (Esoteric-Pull; FP16) e a documentação como fonte de ideias.

## 4. Simuladores de tornado de código aberto

A oferta é fraca: quase tudo é campo de força radial simples aplicado a corpos rígidos.

| Projeto | Licença | Motor | Estado | O que é | O que aproveitar |
|---|---|---|---|---|---|
| [geomerix/twisterforge](https://gitlab.inria.fr/geomerix/public/twisterforge) | não verificada | C++ (+ Houdini para refinamento e render) | criado em 11/2024 | Código do artigo **TwisterForge**: filamento de vórtice (Biot–Savart, indução local, espelhamento no chão) + função de corrente de Stokes por spline; partículas advectadas no campo fechado; < 30 ms por passo para 15 mil partículas em CPU, segundo os slides dos autores | **Modelo cinemático do tornado inteiro**, pronto para virar GLSL + GDScript. Conferir a licença antes de adaptar código; as equações estão no artigo |
| [Habrador/Unity-Tornado-Simulator](https://github.com/Habrador/Unity-Tornado-Simulator) | MIT | Unity (C#) | 2021 (projeto de 2016, verificado no Unity 2020 LTS), 41★ | Tornado que interage com o ambiente, inclusive nuvens | Estrutura de jogo: como o tornado puxa e solta objetos; referência de "sensação" mais do que de física |
| [fettstorch/UnityTornadoSimulation](https://github.com/fettstorch/UnityTornadoSimulation) | **sem licença** | Unity (C#) | 2019, 22★ | Simulação física de tornado com corpos rígidos | Só leitura |
| [kryC1/TornadoSimulation](https://github.com/kryC1/TornadoSimulation) | **sem licença** | Unity (C#) | 2025 | Forças e peso dos detritos ajustáveis em tempo de execução | Só leitura; ideia de painel de ajuste |
| [patrickrb/threejsTornado](https://github.com/patrickrb/threejsTornado) | **sem licença** | three.js | 2017 | Tornado em WebGL com partículas | Só leitura |
| [pobratime/Burgers-vortex](https://github.com/pobratime/Burgers-vortex) | **sem licença** | Python | 11/2026 | Trajetórias no vórtice de Burgers | Conferir as fórmulas do documento 04 contra uma implementação independente |
| [danilodelucio/DL_TornadoShader](https://github.com/danilodelucio/DL_TornadoShader) | MIT | Blender (shader procedural, sem simulação) | 12/2025 | Funil só com nós de shader | Receita de **aparência** do funil por ruído em camadas, útil para o raymarch |
| NOAA SciJinks, simulador de tornado | (página educativa, não é código reutilizável) | Web | — | Controles de diâmetro e de diferença de pressão no núcleo | Bom exemplo de interface didática com dois botões |

Não encontrei simulador de tornado em **Unreal** nem em **Godot** com código aberto e física de vento além de força radial.

## 5. Jogos de referência (fechados)

| Jogo | Plataforma / motor | Dados confirmados | O que observar |
|---|---|---|---|
| **Tornado: Research and Rescue** (Sam Kennedy) | Steam, acesso antecipado desde 29/05/2023; motor não confirmado | Mundo aberto anos 1990, radar Doppler, sondas; **cidades procedurais e dano procedural, sem modelos pré-quebrados** (texto da página da loja); avaliações "muito positivas" | A solução de destruição procedural em casas montadas por peças é o alvo mais parecido com o nosso. Jogar e observar a granularidade das peças |
| **Storm Chasers** (Little Cloud Games) | Steam, 28/06/2019; **Unity** (segundo o SteamDB) | Multijogador, fotografar tornados, "física realista de tornado com ventos fortes e destruição de objetos" | Loop de jogo e legibilidade do perigo; como o vento afeta veículo e câmera |
| **OUTBRK** (Sublime) | Steam, acesso antecipado desde 28/06/2024; motor não confirmado | Mapa de 25×25 km, sistema de tempestade descrito como cientificamente preciso; crítica elogia a ambição e reclama de desempenho e polimento | Escala de supercélula (nuvem-mãe, precipitação, radar). Alerta de escopo: desempenho foi o ponto fraco |
| **Twisted** (Willzuh e Siryzm) | Roblox (beta) | Sistemas extensos de vento, dano e detritos; reação dos objetos cresce com a proximidade do tornado (árvores dobrando, postes balançando), segundo a Kotaku | **Resposta gradual ao vento antes da destruição** (dobrar, balançar, soltar telhas) comunica intensidade melhor que o colapso em si |
| **Teardown** (Tuxedo Labs, Dennis Gustafsson) | Steam; motor próprio de voxels | Mundo totalmente destrutível em voxels; o criador vem de middleware de física (Meqon); destruição não é sincronizada enviando voxels, parte da rede depende de determinismo | Destruição por **volumes de voxels como corpos rígidos**, com separação por conectividade. O blog do autor (voxagon.se) e as entrevistas explicam o raciocínio. Para nós: inspiração para "o que cai quando o apoio some", não para o render |

## 6. Destruição no Godot 4

| Projeto | Licença | Linguagem | Estado | O que faz | Avaliação |
|---|---|---|---|---|---|
| [robertvaradan/voronoishatter](https://github.com/robertvaradan/voronoishatter) | MIT | GDScript | push 06/2026, 91★; Asset Library lista Godot 4.4 e 4.6 | Nó de editor que gera fratura **Voronoi** de malhas convexas e côncavas, com worker multithread e criação rápida de corpos rígidos | **Melhor opção dentro do Godot** para pré-fraturar no editor. Não tem grafo de suporte: é só geometria + corpos |
| [Jummit/godot-destruction-plugin](https://github.com/Jummit/godot-destruction-plugin) | MIT | GDScript | 06/2024, 118★ (lista Godot 4.2) | Nó `Destruction` que troca o objeto intacto pela versão estilhaçada; converte uma lista de malhas em `RigidBody3D`. Feito para usar com o **Cell Fracture do Blender** | Simples e legível; bom ponto de partida para o "troca inteiro → pedaços" |
| [seadaemon/Destronoi](https://github.com/seadaemon/Destronoi) | MIT | GDScript | 01/2025, 38★ (Godot 4.2) | Fragmentação procedural de `RigidBody3D` em tempo de execução com árvore de subdivisão Voronoi | Ler pelo algoritmo (árvore binária de planos); em tempo de execução é caro para muitas casas |
| [ZachAR3/Destructibles-CSharp](https://github.com/ZachAR3/Destructibles-CSharp) | MIT | C# | 10/2026, 64★ (Godot 4.6) | Converte malha de fragmentos em nó com um corpo rígido por fragmento | Exige build .NET do Godot; fora do nosso alvo GDScript |
| [the-dunk/Godot-Destruction](https://github.com/the-dunk/Godot-Destruction) | MIT | GDScript / GDShader | 01/2026, 16★ | Corte de malhas **convexas** por planos em tempo de execução (fatias, furos) | Útil para quebrar tábuas e postes ao meio |
| [Riordan-DC/GlueAddon](https://github.com/Riordan-DC/GlueAddon) | MIT | GDScript + nativo | 10/2024, 48★ — **Godot 3.x** | **Destruição estrutural pré-fraturada com grafo de "cola" e pontos de âncora**; o autor relata desempenho até ~300 nós por estrutura | **Leitura obrigatória** mesmo sendo Godot 3: é o modelo de grafo de suporte da seção (b) do documento 06 já implementado para Godot |
| [Terabase-Studios/Godot-Voxel-Destruction](https://github.com/Terabase-Studios/Godot-Voxel-Destruction) | MIT | GDScript | 11/2026, 64★ | Destruição em voxels com detritos, importa `.vox` | Alternativa se o estilo visual for voxel (Teardown-like) |
| [Zylann/godot_voxel](https://github.com/Zylann/godot_voxel) | MIT | C++ (módulo / GDExtension) | 11/2026, 4,2 mil★ | Motor de voxels completo para Godot | Só se o projeto virar voxel; é uma decisão de arquitetura, não um addon |
| [godot-jolt/godot-jolt](https://github.com/godot-jolt/godot-jolt) | MIT | C++ | 03/2026 (modo manutenção) | Extensão Jolt original | **Não usar**: o Jolt é embutido no Godot desde a 4.4 e é o padrão em projetos novos. A extensão só tem a mais os nós de junta próprios (`JoltHingeJoint3D` etc.) |
| [jrouwe/JoltPhysics](https://github.com/jrouwe/JoltPhysics) | MIT | C++ | ativo, 12,6 mil★ | O motor em si | Documentação de arquitetura e o `PerformanceTest` (cenas de pilha de ragdolls e de convexos sobre malha) para entender limites |

### Referências de arquitetura de destruição (fora do Godot)

| Projeto | Licença | O que aproveitar |
|---|---|---|
| **NVIDIA Blast** dentro de [NVIDIA-Omniverse/PhysX](https://github.com/NVIDIA-Omniverse/PhysX) (`blast/`, versão 5.0.6) | **BSD-3-Clause** | Hierarquia de chunks, **grafo de suporte**, bonds, atores como ilhas conectadas, extensão de tensão `NvBlastExtStress`, ferramentas de autoria (fratura Voronoi, geração de bonds). É agnóstico de motor de física |
| [NVIDIAGameWorks/Blast](https://github.com/NVIDIAGameWorks/Blast) | sem licença detectada pela API (há pasta `PACKAGE-LICENSES`; conferir) | Repositório antigo/independente do SDK; preferir a cópia BSD-3 acima |
| Crate Rust `blast-stress-solver` (docs.rs) | não verificada | Reimplementação compacta do solver de tensão; mais fácil de ler que o C++ original |
| Unreal **Chaos Destruction** (documentação) | proprietário (código visível com conta Epic; não copiar) | Conceitos: Geometry Collection, níveis de cluster, *connection graph*, limiares de dano por nível, *anchor fields* |
| Houdini, nó **Voronoi Fracture** (documentação) | proprietário | Alternativa ao Blender para pré-fratura com controle fino (pontos de fratura por material, fratura de madeira em lascas) |

## 7. Pré-fratura no Blender e exportação glTF

- **Cell Fracture** é um add-on oficial do Blender (hoje distribuído como extensão em extensions.blender.org). Fratura Voronoi a partir de pontos: partículas, vértices do próprio objeto, traços de lápis de cera ou filhos.
- Opções que importam para nós:
  - **Source Limit** — número de pedaços. Para parede de casa: 6–15; telhado: 8–20. Mais que isso vira trabalho para o Jolt.
  - **Noise** — irregularidade dos pontos.
  - **Recursive Shatter** — fratura em níveis (pedaços grandes que se partem de novo): base para hierarquia de chunks.
  - **Margin** — folga entre pedaços. Use ~0,001–0,005 m para o motor de física não começar com interpenetração.
  - **Interior VGroup / Material** — marca as faces internas para aplicar material de "miolo" (madeira lascada, tijolo).
  - **Mass** — pode atribuir massa por volume; exportar como propriedade customizada.
- **Dica de qualidade:** Voronoi puro parece vidro ou pedra. Para madeira, fraturar **por construção** em vez de por Voronoi: modelar a casa já como peças reais (caibros, painéis de parede, telhas em placas, janelas) e usar Cell Fracture só dentro de painéis grandes. É o que dá a leitura correta de "tábuas voando".
- **Fluxo de exportação:**

```
Blender
  casa.blend
    Coleção "casa_A"
      parede_N__chunk_000 … (origem de cada pedaço no centro de massa: Object > Set Origin > Origin to Center of Mass (Volume))
      telhado__chunk_000 …
    Propriedades customizadas por objeto: massa, material_id, ancora (bool), nivel (int)
  Exportar glTF 2.0 (.glb): +Y Up, Apply Modifiers, Custom Properties ligado
Godot
  Sufixos de importação no nome do objeto (ex.: "-convcolonly", "-rigid") geram colisão/corpos automaticamente,
  OU um EditorScenePostImport que:
    lê as propriedades em get_meta("extras")
    cria ConvexPolygonShape3D simplificada (ou BoxShape3D pelo AABB) por pedaço
    monta o grafo de bonds por proximidade de faces (ver documento 06)
    salva um Resource com o grafo ao lado da cena
```

- **Colisão:** não use a malha de render como forma. Para cada pedaço, caixa pelo AABB orientado ou envoltória convexa com ≤ 16–32 vértices.
- **Desempenho de render:** os pedaços intactos devem ser **uma malha só** (ou `MultiMesh`) até quebrar; trocar para pedaços individuais só no momento da fratura. Centenas de `MeshInstance3D` por casa × dezenas de casas derruba o quadro antes de a física pesar.

## 8. Partículas em GPU com colisão no Godot

Não encontrei um repositório dedicado e bem mantido de "partículas em compute com colisão" para Godot 4. O que existe:

| Recurso | Onde | O que oferece |
|---|---|---|
| Colisão nativa de `GPUParticles3D` | Documentação oficial (tutorial "3D particle collisions") | Nós `GPUParticlesCollisionBox3D`, `Sphere3D`, **`SDF3D`** (assado no editor, estático, só Forward+ e Mobile) e **`HeightField3D`** (gerado em tempo de execução, com *follow camera*, sem suporte a saliências). Avisos: partículas rápidas atravessam colisores finos (aumentar espessura ou `Fixed FPS`) e o AABB de visibilidade precisa cobrir o colisor |
| Demo `3d/particles` | godot-demo-projects (MIT) | Exemplos de colisão, atratores, sub-emissores e trilhas |
| Partículas guiadas por textura 3D | Marko534/godot-fluidsim-lbm (MIT) | Shader de partículas lendo o campo de vento em `sampler3D` |
| Partículas em compute em escala | Miotismon/mls-mpm-godot (MIT), SebLague/Fluid-Sim (MIT, Unity) | Buffers de estado em compute, hash espacial |
| `Texture3DRD` / `Texture2DRD` | Documentação oficial | Ponte entre textura do `RenderingDevice` e `ShaderMaterial` / shader de partículas |

Recomendação detalhada (compute próprio versus `GPUParticles3D`) no documento 06, seção (d).

## 9. Lacunas (o que teremos de escrever)

1. Solver euleriano 3D MAC com obstáculos em compute para Godot — **já temos** no projeto irmão; adaptar.
2. Modelo analítico de tornado com eixo curvo, em GLSL e GDScript com paridade — escrever a partir do artigo TwisterForge e do documento 04.
3. Grafo de suporte com dano por tensão para Godot 4 — escrever em GDScript (ou GDExtension se pesar), tendo o Blast e o GlueAddon como referência.
4. Partículas de detrito em compute com colisão contra heightfield/SDF — escrever; as peças estão descritas no documento 06.
5. Acoplamento vento (GPU) → corpos rígidos (CPU) — escrever; o oceanfft é o exemplo análogo mais próximo.

## Fontes

**Godot: fluido, compute e volume**
- https://github.com/Marko534/godot-fluidsim-lbm (MIT)
- https://github.com/artishow-smoke/Smoke (sem licença)
- https://github.com/Switchbreak/EulerianFluidSolver (MIT)
- https://github.com/Jules5/godot-fluid-simulation (MIT)
- https://github.com/Miotismon/mls-mpm-godot (MIT) e https://miotismon.github.io/projects/mls-mpm-godot/
- https://godotengine.org/asset-library/asset/5116 (3D SPH Fluid Simulation)
- https://github.com/HungryProton/godot_volumetric_smoke (MIT)
- https://github.com/godotengine/godot-demo-projects (MIT)
- https://github.com/GarrettGunnell/Acerola-Compute (MIT)
- https://github.com/DevPoodle/compute-shader-plus (MIT)
- https://github.com/tessarakkt/godot4-oceanfft (MIT)
- https://github.com/Bonkahe/SunshineClouds2 (MIT)
- https://github.com/clayjohn/godot-volumetric-cloud-demo-v2
- https://github.com/DevPrice/godot-slang (MIT)
- Documentação de compute shaders do Godot: https://docs.godotengine.org/en/4.4/tutorials/shaders/compute_shaders.html

**Fluido fora do Godot**
- https://github.com/ProjectPhysX/FluidX3D e https://github.com/ProjectPhysX/FluidX3D/blob/master/LICENSE.md
- https://github.com/Scrawk/GPU-GEMS-3D-Fluid-Simulation (MIT)
- https://github.com/keijiro/StableFluids (Unlicense)
- https://github.com/PavelDoGreat/WebGL-Fluid-Simulation (MIT)
- https://github.com/SebLague/Fluid-Sim (MIT)
- https://github.com/AgrosAmad/CycloCore (MPL-2.0)

**Tornado**
- https://gitlab.inria.fr/geomerix/public/twisterforge ; artigo: https://doi.org/10.1145/3677388.3696335 ; slides: https://jiongchen.github.io/files/tornado-slides.pdf
- https://github.com/Habrador/Unity-Tornado-Simulator (MIT)
- https://github.com/fettstorch/UnityTornadoSimulation (sem licença)
- https://github.com/kryC1/TornadoSimulation (sem licença)
- https://github.com/patrickrb/threejsTornado (sem licença)
- https://github.com/pobratime/Burgers-vortex (sem licença)
- https://github.com/danilodelucio/DL_TornadoShader (MIT)
- NOAA SciJinks, simulador de tornado: https://scijinks.gov/tornado-simulation

**Jogos**
- Tornado: Research and Rescue: https://store.steampowered.com/app/2250550/Tornado_Research_and_Rescue/
- Storm Chasers: https://store.steampowered.com/app/862800/Storm_Chasers/ e https://steamdb.info/app/862800/info
- OUTBRK: https://store.steampowered.com/app/1107320/OUTBRK/ ; crítica da PC Gamer: https://pcgamer.com/games/action/i-was-almost-gleefully-torn-apart-by-a-tornado-in-this-ambitious-janky-storm-chasing-simulator
- Twisted (Roblox): https://www.roblox.com/games/6161235818/Twisted-BETA ; Kotaku: https://kotaku.com/twister-video-game-roblox-server-twisted-tornado-1850675932
- Teardown: https://store.steampowered.com/app/1167630/Teardown/ ; blog do autor: https://blog.voxagon.se/ ; entrevista (Software Engineering Daily): https://softwareengineeringdaily.com/2025/01/02/teardown-and-voxel-based-rendering-with-dennis-gustafsson/ ; 80.lv: https://80.lv/articles/teardown-developer-breaks-down-multiplayer-and-voxel-destruction-tech

**Destruição**
- https://github.com/robertvaradan/voronoishatter (MIT) e https://godotengine.org/asset-library/asset/3918
- https://github.com/Jummit/godot-destruction-plugin (MIT)
- https://github.com/seadaemon/Destronoi (MIT)
- https://github.com/ZachAR3/Destructibles-CSharp (MIT)
- https://github.com/the-dunk/Godot-Destruction (MIT)
- https://github.com/Riordan-DC/GlueAddon (MIT)
- https://github.com/Terabase-Studios/Godot-Voxel-Destruction (MIT)
- https://github.com/Zylann/godot_voxel (MIT)
- https://github.com/godot-jolt/godot-jolt (MIT) e https://github.com/jrouwe/JoltPhysics (MIT)
- Jolt `PerformanceTest`: https://github.com/jrouwe/JoltPhysics/blob/master/Docs/PerformanceTest.md
- Godot, "Using Jolt Physics": https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html
- NVIDIA PhysX + Blast (BSD-3-Clause): https://github.com/NVIDIA-Omniverse/PhysX
- Blast, solver de tensão: https://nvidia-omniverse.github.io/PhysX/blast/docs/api/extensions/ext_stress.html
- Blast, repositório antigo: https://github.com/NVIDIAGameWorks/Blast
- Unreal Chaos Destruction: https://dev.epicgames.com/documentation/en-us/unreal-engine/chaos-destruction-in-unreal-engine
- Houdini Voronoi Fracture: https://www.sidefx.com/docs/houdini/nodes/sop/voronoifracture.html
- Blender Cell Fracture: https://extensions.blender.org/add-ons/cell-fracture/

**Partículas**
- Godot, colisão de partículas 3D: https://docs.godotengine.org/en/stable/tutorials/3d/particles/collision.html
- Godot, `GPUParticlesCollisionHeightField3D`: https://docs.godotengine.org/en/stable/classes/class_gpuparticlescollisionheightfield3d.html
- Godot, `Texture3DRD`: https://docs.godotengine.org/en/stable/classes/class_texture3drd.html

## Não confirmado neste documento

- **Licença do repositório TwisterForge** (GitLab do Inria): a API pública não informou; abrir o repositório e conferir antes de adaptar código.
- **Motor** de Tornado: Research and Rescue e de OUTBRK: não aparece nas fontes consultadas. Storm Chasers é Unity segundo o SteamDB.
- Como o Twisted (Roblox) modela o tornado internamente: sem documentação dos desenvolvedores.
- Detalhes técnicos da destruição do Teardown (conectividade, integridade estrutural): as fontes achadas são entrevistas gerais; a explicação técnica está no blog e em palestras do autor, que não foram lidos em detalhe.
- Compatibilidade de cada addon de destruição com **Godot 4.8 + Jolt**: nenhum README declara. Testar no projeto.
- Licenças dos repositórios `NVIDIAGameWorks/Blast` e `clayjohn/godot-volumetric-cloud-demo-v2`: a API do GitHub não reconheceu um identificador padrão; ler o arquivo de licença de cada um.
- Licença do crate `blast-stress-solver`: não verificada.
