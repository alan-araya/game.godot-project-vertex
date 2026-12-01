# 06 — Destruição e corpos rígidos no Godot 4.8 (Jolt) sob vento de tornado

> Pesquisa feita em 01/12/2026. Alvo: Godot 4.8, GDScript, Jolt embutido, RTX 4060 Laptop, 60 fps.
> Onde aparece **[estimativa]**, o número é ordem de grandeza para ponto de partida de calibração, não dado medido nem citado.
> Documentos relacionados: 04 (campo de vento), 05 (projetos e addons).

## 0. Visão geral: três níveis de detalhe para o que voa

| Nível | O que é | Quantidade alvo | Onde vive | Colide com |
|---|---|---|---|---|
| **N1 — Estrutural** | Casas, galpões, postes, árvores: peças presas por ligações que quebram | 20–60 construções, 10–40 peças cada | CPU: grafo de suporte + corpos Jolt **congelados** | tudo (enquanto estático, custa quase nada) |
| **N2 — Corpos rígidos** | Peças que descolaram: telhado, painel de parede, carro, caixa d'água | **200–600 ativos ao mesmo tempo** [estimativa] | CPU: `RigidBody3D` no Jolt | terreno, construções, outros N2 |
| **N3 — Detritos em massa** | Telhas, tábuas pequenas, galhos, folhas, poeira grossa | 50–300 mil | GPU: partículas em compute | terreno (heightfield) e SDF grosso do vilarejo; **não** colidem entre si nem com N2 |

A regra de ouro: **cada peça só sobe de custo quando precisa**. Casa intacta = 1 malha + 1 corpo estático. Peça solta = N2 por alguns segundos. Peça que saiu de perto da câmera, parou ou ficou pequena = vira N3 ou some.

---

## (a) MVP — objeto inteiro que "descola" quando a carga passa do limiar

### a.1 Carga de vento num objeto

Pressão dinâmica e força:

```
q   = ½ · ρ · |u_rel|²                 # ρ ≈ 1,2 kg/m³ ; u_rel = u_vento − v_objeto
F_D = q · C_D · A_frontal              # na direção de u_rel
F_L = q · C_L · A_planta               # sustentação/sucção (para cima em telhados)
```

Ordem de grandeza de `q`: 30 m/s → 0,54 kPa; 50 m/s → 1,5 kPa; 70 m/s → 2,9 kPa; 90 m/s → 4,9 kPa; 120 m/s → 8,6 kPa. A carga cresce com o **quadrado** da velocidade: entre EF1 e EF4 há um fator ~5.

Coeficientes de partida para calibrar **[estimativa, valores típicos de engenharia de vento; ajustar pelo jogo]**:

| Peça | Coeficiente | Área | Observação |
|---|---|---|---|
| Parede a barlavento | `C_p ≈ +0,8` | área da parede | empurra para dentro |
| Parede a sotavento | `C_p ≈ −0,5` | idem | suga para fora |
| Telhado (média) | `C_p ≈ −0,9 a −1,3` | área em planta | **sucção para cima**; cantos e beirais chegam a −2 ou −3 |
| Pressão interna, casa fechada | `±0,18` | — | |
| Pressão interna, **janela/porta rompida a barlavento** | `≈ +0,55` | — | soma com a sucção externa do telhado: é o que arranca o telhado |
| Objeto compacto solto (caixa, carro) | `C_D ≈ 1,0–1,2` | área frontal | |
| Chapa ou placa | `C_D ≈ 1,2` (frontal), `C_L` até ~1 | área da chapa | plana, gira, voa longe |
| Barra (tábua, poste) | `C_D ≈ 1,0–2,0` | comprimento × largura | |

Parcela específica de tornado: a **queda de pressão estática** do núcleo (`Δp`, documento 04, seção 2.1). Uma casa fechada atravessada pelo núcleo vê a pressão externa cair dezenas de hPa em 1–2 s; o ar interno empurra paredes e telhado para fora. Para jogo: some `k_vedação · Δp(x)` à pressão interna, com `k_vedação` entre 0 (casa toda aberta, equaliza na hora) e ~0,5.

### a.2 Critério de descolamento

Para cada objeto ancorado, por *tick* de avaliação:

```
carga      = |F_vento + F_pressão_interna|             # N
resistência = R_fixação + μ · max(0, P − F_sustentação) # fixação + atrito do peso próprio
razão      = carga / resistência
dano      += max(0, razão − 1) · dt / τ_fadiga          # acumula; rajada curta não arranca
se dano ≥ 1  →  descola
```

- `R_fixação` é o parâmetro de autoria por tipo de objeto (parafusado, pregado, apenas apoiado).
- A acumulação com `τ_fadiga` (0,3–1,0 s) evita destruição instantânea ao primeiro pico e dá o efeito de "aguentou… aguentou… foi".
- Para objetos **soltos** (carros, lixeiras, móveis de jardim), a literatura de detritos levados pelo vento usa o **número de Tachikawa**, razão entre força aerodinâmica e peso:

```
K = ρ · U² · A / (2 · m · g)
```

  `K` próximo de 1 é o critério usual de início de movimento para detritos compactos soltos; `K` grande = voa longe. Serve também para decidir, na autoria, quais objetos "merecem" voar em cada intensidade.

Calibração pela escala EF (indicadores de dano para casas de 1–2 famílias, velocidades esperadas de rajada de 3 s) **[valores citados de memória da tabela FR12 do SPC; conferir na fonte]**: perda de cobertura do telhado ~35 m/s (79 mph); levantamento do deque do telhado ~43 m/s (97 mph); grandes seções do telhado removidas ~55 m/s (122 mph); paredes externas caem ~59 m/s (132 mph); maioria das paredes cai ~68 m/s (152 mph); laje varrida ~89 m/s (200 mph). Ajuste `R_fixação` para que cada tipo de peça descole nessas faixas.

### a.3 Troca estático → dinâmico no Godot

```gdscript
# Intacto: RigidBody3D já existe, congelado. Custo de simulação ≈ zero.
body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
body.freeze = true

func descolar(body: RigidBody3D, vento: Vector3) -> void:
    body.freeze = false
    body.sleeping = false
    # impulso inicial coerente com a carga que venceu a fixação (evita "cair parado")
    body.apply_central_impulse(vento.normalized() * body.mass * 2.0 + Vector3.UP * body.mass * 1.5)
    body.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * body.mass)
    WindBodies.registrar(body)        # passa a receber força aerodinâmica (seção d.4)
```

Vantagens de usar `RigidBody3D` congelado em vez de trocar `StaticBody3D` por `RigidBody3D`: não instancia nada no momento crítico, mantém `RID`, camadas e formas. Alternativa quando a casa inteira é **uma** malha: manter um único `StaticBody3D` com várias formas e só criar os corpos das peças na primeira fratura (um *pool* pré-alocado evita engasgo).

### a.4 Resposta gradual antes de quebrar

Barato e com muito retorno visual (é o que o Twisted faz bem, documento 05):

- `razão` entre 0,3 e 1: balançar por shader de vértice (árvores, postes, placas), vibrar telhas, soltar partículas N3 da peça (telhas, poeira) com taxa ∝ `razão²`.
- Som: intensidade do rangido ∝ `razão`.
- Vidro quebra cedo (~45 m/s) e **muda a pressão interna** da casa (a.1): dá uma cadeia causal legível — janela estoura, telhado sai.

---

## (b) Peças pré-fraturadas unidas por ligações que quebram

### b.1 O modelo (PhysX Blast, Chaos, Havok Destruction)

Os três sistemas compartilham a mesma estrutura de dados:

1. **Chunks em hierarquia.** O objeto é uma árvore: raiz = prédio inteiro; filhos = telhado, paredes; netos = painéis, tábuas. Fratura feita **antes** (ferramenta de autoria), não em tempo de execução.
2. **Grafo de suporte.** Um nível da hierarquia é escolhido como "nível de suporte". Cada chunk desse nível é um **nó**; cada superfície de contato entre dois chunks vizinhos é um **bond** (aresta) com área, centroide e normal. No Blast, só alguns chunks têm nó ("support chunks"), e o índice do nó é diferente do índice do chunk.
3. **Atores = ilhas conectadas.** Enquanto os bonds estão inteiros, todos os chunks formam **um único corpo rígido** composto. Quando bonds quebram, roda-se detecção de ilhas no grafo; cada ilha nova vira um ator (corpo rígido) novo. Ilhas ligadas a um chunk **âncora** (preso ao mundo) continuam estáticas.
4. **Dano.** Dois caminhos: (i) *dano direto* — impacto ou explosão reduz a "saúde" dos bonds num raio; (ii) *dano por tensão* — um solver calcula o esforço que cada bond carrega para sustentar a estrutura sob gravidade e forças externas, e quebra os que passam do limite. **Para vento, o caminho (ii) é o que importa.**
5. **Sub-suporte.** Abaixo do nível de suporte, um chunk isolado que recebe mais dano simplesmente se parte nos filhos (sem grafo).

No Unreal Chaos o equivalente chama-se Geometry Collection, com níveis de *cluster*, *connection graph* e limiares de dano por nível; âncoras são definidas por *anchor fields*.

### b.2 O solver de tensão do Blast (`NvBlastExtStress`)

Da documentação: o solver trabalha sobre o grafo de bonds e **espalha iterativamente as forças pelos bonds que ligam os nós do grafo de suporte**. Pontos-chave:

- Entradas por nó: massa, posição, se é estático (âncora). Forças: gravidade e forças/impulsos externos aplicados em nós específicos.
- Saída por bond: esforço decomposto em **tração, compressão e cisalhamento** em relação à normal do bond, cada um com limite próprio. Nas versões recentes há dois limites por modo: *elástico* (abaixo dele, sem dano) e *fatal* (acima, quebra na hora); entre os dois, o dano acumula.
- **Redução de grafo:** `graphReductionLevel` funde nós em passadas; o grafo fica ~2^nível vezes menor. Troca qualidade por velocidade.
- O número de iterações por quadro é limitado; o solver converge ao longo de vários quadros (a estrutura "demora" a perceber que perdeu o apoio, o que na prática fica bem).
- É preciso avisar o solver quando atores são criados ou destruídos, para ele atualizar o grafo interno.
- Há render de depuração (bonds coloridos pelo esforço) — indispensável para calibrar. **Copie essa ideia.**

Licença: Blast 5.x dentro do repositório `NVIDIA-Omniverse/PhysX` é **BSD-3-Clause**, e a biblioteca é independente de motor de física. Dá para (1) reimplementar a ideia em GDScript, (2) embrulhar o Blast numa GDExtension C++. Para o tamanho deste projeto, (1) basta.

### b.3 Versão simplificada para GDScript

Estruturas (um `Resource` por tipo de construção, gerado na importação):

```gdscript
class_name SupportGraph extends Resource
@export var massa: PackedFloat32Array          # por chunk
@export var centro: PackedVector3Array         # centro de massa local
@export var area_vento: PackedVector3Array     # área projetada por eixo local (x, y, z) para carga de vento
@export var ancora: PackedByteArray            # 1 = preso à fundação
@export var bond_a: PackedInt32Array           # chunk A
@export var bond_b: PackedInt32Array           # chunk B
@export var bond_area: PackedFloat32Array      # m²
@export var bond_normal: PackedVector3Array    # de A para B
@export var bond_centro: PackedVector3Array
@export var bond_tipo: PackedByteArray         # índice numa tabela de materiais de ligação
```

Geração dos bonds na importação: para cada par de chunks com AABBs a menos de ~2 cm, estimar a área de contato (interseção dos AABBs projetada no plano de separação, ou faces coplanares opostas). O Blast faz isso com mais rigor nas ferramentas de autoria; para casas montadas por peças retangulares, o AABB resolve.

Tabela de ligação por tipo **[estimativa — unidade de jogo, calibrar pela escala EF]**:

| Ligação | Tração (kPa) | Cisalhamento (kPa) | Comentário |
|---|---|---|---|
| Telha / cobertura no deque | 2–4 | 3–5 | sai primeiro |
| Deque no caibro (pregado) | 4–8 | 8–12 | |
| Telhado na parede (prego em ângulo) | 5–10 | 10–15 | ponto fraco clássico |
| Telhado na parede (cinta metálica) | 15–30 | 20–30 | "casa reforçada": bom contraste de gameplay |
| Parede na fundação (chumbador) | 20–40 | 20–40 | |
| Alvenaria | 50–150 (compressão alta, tração baixa) | 30–60 | quebra por flexão; simplificar |

**Solver em dois níveis de fidelidade:**

*Nível 1 — carga local (comece aqui).* Cada chunk recebe a força do vento; ela é dividida entre seus bonds em proporção à área; o bond quebra se a tensão passar do limite.

```
para cada chunk i (não ancorado):
    F_i = carga_vento(i) + m_i · g
para cada bond b = (i, j):
    F_b  = F_i · (A_b / ΣA_i) − F_j · (A_b / ΣA_j)      # esforço transmitido (antissimétrico)
    σ_n  = dot(F_b, n_b) / A_b                           # > 0 tração, < 0 compressão
    τ    = |F_b − dot(F_b, n_b) · n_b| / A_b             # cisalhamento
    r    = max(σ_n / lim_tração, −σ_n / lim_compressão, τ / lim_cisalhamento)
    dano_b += max(0, r − 1) · dt / τ_fadiga
    se dano_b ≥ 1: quebrar(b)
```

Não propaga carga pela estrutura (o telhado inteiro puxando a parede), mas é O(bonds), trivial, e com vento como força dominante dá resultados convincentes.

*Nível 2 — propagação por caminho de suporte.* A carga de cada chunk precisa chegar a uma âncora; cada bond carrega a soma das cargas de tudo o que depende dele.

```
1. BFS a partir das âncoras → pai[i], profundidade[i]   (árvore geradora de suporte)
2. Em ordem decrescente de profundidade:
       carga_acum[i] = F_i + Σ carga_acum[filhos de i]
       momento_acum[i] = Σ (centro_filho − centro_bond) × carga_acum[filho]     # opcional: flexão
3. Para o bond (i, pai[i]): F_b = carga_acum[i]; decompor em σ_n e τ; somar a tensão de flexão M·c/I se usar momento
4. Bonds fora da árvore (redundantes): repartir a carga entre caminhos alternativos em 2–4 iterações de relaxação
       (é isto que o solver do Blast faz de forma geral: iterar até equilibrar)
5. Quebrar bonds acima do limite; se algo quebrou, refazer do passo 1 no próximo tick
```

Este nível produz o efeito de **colapso progressivo**: sai o telhado, as paredes perdem o travamento, uma parede cai e leva a vizinha.

*Ilhas e criação de corpos:*

```
após quebrar bonds:
    componentes = componentes_conexos(chunks, bonds_inteiros)        # union-find ou BFS
    para cada componente C:
        se contém âncora:      continua estático
        senão, se |C| == 1:    chunk vira RigidBody3D (N2) — ou N3 se for pequeno demais
        senão:                 UM RigidBody3D composto com as formas de todos os chunks de C,
                               herdando velocidade inicial do vento; o grafo interno de C continua valendo
```

Orçamento: avaliar **no máximo 2–4 construções por quadro**, em rodízio, priorizando as que estão dentro de ~3·R_c do tornado. Uma casa de 30 chunks e ~80 bonds em GDScript custa dezenas de microssegundos no nível 1 **[estimativa]**. Se pesar, mover para `WorkerThreadPool` (o grafo é dado puro) ou para GDExtension.

### b.4 Por que não usar juntas do motor de física

Ligar cada par de peças com `Generic6DOFJoint3D` e esperar a junta "estourar" parece simples, mas:

- cada peça precisa ser um corpo **ativo** desde o início (30 corpos + 80 juntas por casa × 40 casas = inviável);
- pilhas de corpos com juntas rígidas tremem e explodem;
- os nós de junta padrão do Godot não expõem a força aplicada para decidir a quebra (a extensão Godot Jolt antiga tinha nós de junta próprios; o módulo embutido não os inclui);
- o Jolt embutido não suporta várias propriedades de limite suave das juntas do Godot.

Use juntas só para casos pontuais e visíveis: porta batendo na dobradiça, placa pendurada, fio entre postes.

### b.5 Autoria

Fluxo Blender → glTF → grafo está no documento 05, seção 7. Resumo: modelar casas **por peças construtivas** (painéis, caibros, placas de telhado), usar Cell Fracture apenas dentro de painéis grandes, origem de cada peça no centro de massa, propriedades customizadas (`massa`, `material_id`, `ancora`) exportadas no glTF e lidas num `EditorScenePostImport`. O addon VoronoiShatter (MIT) faz a fratura dentro do Godot se preferir não sair do editor.

---

## (c) Limites práticos do Jolt no Godot

### c.1 O que as fontes dizem

- Jolt é **embutido desde o Godot 4.4** e é o padrão para projetos novos; em projeto antigo, mudar em *Project Settings > Physics > 3D > Physics Engine*.
- **Não há número oficial** de "quantos `RigidBody3D` ativos a 60 fps" na documentação do Godot nem na do Jolt. O que existe:
  - o `PerformanceTest` do Jolt, com cenas como **pilha de ragdolls com 3.680 corpos** e **484 formas convexas caindo sobre malha de 2.000 triângulos**, usadas para medir escala multicore (os resultados estão em material à parte, não lido aqui);
  - um relato de fórum de um projeto Godot com Jolt: ~6.000 entidades a ~90 fps e ~7.000 a ~60 fps, porém instável e com muito ajuste de *tick*, threads e colisão;
  - benchmarks de terceiros (projeto Rapier) com Jolt levando 12–25 ms por passo em cenas de pilha com milhares de corpos num Apple M1 — fonte concorrente, usar com cautela.
- Ou seja: **milhares** de corpos simples são possíveis no motor; o gargalo no nosso caso tende a ser **o que roda por corpo em GDScript** e o número de **pares de contato**, não o solver do Jolt.

### c.2 Orçamento recomendado [estimativa — medir no hardware alvo]

| Item | Alvo inicial | Teto a testar |
|---|---|---|
| Corpos N2 ativos (acordados) | 200–400 | 800–1.500 com caixas e sem script por corpo |
| Corpos congelados/adormecidos | milhares, sem problema | — |
| Vértices por envoltória convexa | ≤ 16 | 32 |
| Formas por corpo composto | ≤ 8 | 16 |
| Tempo de física por *tick* | ≤ 4 ms | 6 ms |

Como medir (deixar na tela durante o desenvolvimento):

```gdscript
Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)
Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)
Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)      # segundos
```

Cena de teste obrigatória antes de fechar o orçamento: soltar N caixas e N envoltórias convexas dentro do campo de vento analítico, N = 250, 500, 1.000, 2.000, em build de exportação (não no editor), registrando os quatro monitores.

### c.3 Regras que seguram o desempenho

**Formas**
- Preferir, nesta ordem: `BoxShape3D`, `SphereShape3D`, `CapsuleShape3D`, `CylinderShape3D`, `ConvexPolygonShape3D` simplificada. **Nunca** `ConcavePolygonShape3D` (trimesh) em corpo dinâmico.
- Terreno: `HeightMapShape3D`. Construções intactas: caixas ou convexas por peça em corpo estático/congelado.
- Margem de colisão no Jolt: ele **encolhe** a forma antes de aplicar a casca arredondada (o tamanho final não cresce), controlado por *Collision Margin Fraction*. Peças muito finas (telha de 2 cm) ficam problemáticas: dar espessura mínima de colisão de ~5–10 cm.

**Camadas de colisão (sugestão)**

| Camada | Conteúdo | Máscara (colide com) |
|---|---|---|
| 1 | Terreno | — |
| 2 | Estrutural intacto (congelado) | — |
| 3 | N2 grande (telhado, parede, carro) | 1, 2, 3 |
| 4 | N2 pequeno (tábua, caixa) | 1, 2 — **não** colide com 3 nem com 4 |
| 5 | Jogador / veículo | 1, 2, 3, 4 |

Tirar a colisão pequeno × pequeno é o maior ganho individual: num tornado, os detritos estão todos no mesmo lugar e o número de pares cresce com o quadrado.

**Sono e ciclo de vida**
- Manter `can_sleep = true`. Corpo adormecido custa quase nada.
- **Armadilha:** corpo adormecido não recebe `_integrate_forces`, logo não "sente" o vento voltar. O gerenciador de vento precisa acordá-lo: a baixa frequência (2–5 Hz), percorrer os adormecidos próximos ao tornado e fazer `sleeping = false` se `K` (Tachikawa, seção a.2) passar de ~0,5.
- **Armadilha inversa:** com vento aplicado todo *tick*, o corpo nunca adormece. Abaixo de um limiar de `q`, **não aplicar força nenhuma** (zona morta), para ele assentar.
- Rebaixamento: N2 parado por > 3 s e fora do raio do tornado → `freeze = true` (vira cenário) ou é removido com *fade*. N2 a mais de X metros da câmera ou acima do teto de quantidade → vira partícula N3 (mesma posição e velocidade) e o corpo volta ao *pool*.
- *Pool* de corpos pré-instanciados: criar `RigidBody3D` com formas no meio do colapso causa engasgo.

**Configurações do Jolt (Project Settings > Physics > Jolt Physics 3D)**
- `simulation/velocity_steps` e `simulation/position_steps`: reduzir um pouco se o tempo de física estourar; detritos voando toleram menos precisão.
- `simulation/allow_sleep`, `sleep_velocity_threshold`, `sleep_time_threshold`: aumentar o limiar de velocidade faz os detritos assentarem mais cedo.
- CCD (`continuous_cd`) só em poucos objetos grandes e rápidos (carro arremessado); **desligado** nos demais.
- `limits/…`: há tetos de corpos, pares e restrições de contato, e o tamanho do buffer temporário (`temporary_memory_buffer_size`). Se aparecerem avisos de estouro num colapso grande, aumentar.
- `generate_all_kinematic_contacts` desligado (padrão).
- *Run On Separate Thread* existe, mas a documentação o descreve como pouco testado/experimental.
- *Tick* de física: 60 Hz. Se precisar de folga, 30 Hz com interpolação de física ligada é aceitável para detritos.

**Script**
- **Não colocar script com `_integrate_forces` em cada detrito.** Mil chamadas de GDScript por *tick* custam mais do que o Jolt inteiro. Usar um gerenciador único (seção d.4).

---

## (d) Detritos em massa na GPU e acoplamento com o vento

### d.1 Partículas em compute (N3)

Estado em *storage buffers* (32 bytes por partícula; 200 mil = 6,4 MB):

```glsl
struct Particula {
    vec4 pos_vida;      // xyz posição, w vida restante (≤ 0 = livre)
    vec4 vel_tipo;      // xyz velocidade, w tipo (índice em tabela: massa/área, C_D, w_terminal, malha)
};
// opcional (+16 B): quaternion de orientação; ou gerar a rotação no vértice a partir de hash(id) + tempo·|v|
```

Passo por partícula:

```glsl
vec3 u    = vento_analitico(p)                      // camada A (documento 04) — mesma função da CPU
          + textureLod(vento_grade, uvw(p), 0.0).xyz // camada B, se dentro da caixa
          + curl_noise(p * freq, t) * amp;           // camada C
vec3 rel  = u - v;
float k   = 0.5 * RHO * CD[tipo] * AREA_SOBRE_MASSA[tipo];      // [1/m]
vec3 a    = k * length(rel) * rel + vec3(0.0, -G, 0.0);
// arrasto quadrático é rígido: integrar de forma semi-implícita para não explodir com dt grande
float s   = k * length(rel) * dt;
v        += (rel * s) / (1.0 + s) + vec3(0.0, -G, 0.0) * dt;
p        += v * dt;
```

Emissão: quando uma peça N1/N2 quebra ou é rebaixada, a CPU grava um **evento de emissão** (posição, AABB, velocidade, tipo, quantidade) num buffer pequeno; o compute preenche partículas livres. Para achar partículas livres sem lista: usar o buffer como anel (índice de escrita global) e aceitar sobrescrever as mais antigas.

### d.2 Colisão das partículas

| Alvo | Dado | Custo | Quando usar |
|---|---|---|---|
| **Terreno (heightfield)** | Textura 2D `R16F`/`R32F` de altura (a mesma do `HeightMapShape3D`) | 1 leitura (3 se quiser normal por diferença finita) | **Sempre.** Resolve 90% dos casos |
| **Vilarejo (SDF)** | Textura 3D `R16F` de distância com sinal, grossa (0,5–1 m por voxel), **ou** a própria lista de OBB usada na voxelização do vento | 1 leitura (4 para o gradiente) ou loop em ≤ 16 OBBs próximos via bins 2D | Para os detritos baterem e escorrerem pelas paredes. Atualizar ao destruir: remover o OBB ou regravar a região |
| **Buffer de profundidade** | Profundidade + normal da câmera | 1 leitura | Barato, mas só existe o que está na tela e do lado visível; partículas atrás de casas atravessam. Usar só como complemento estético |
| **Ocupação da grade de vento** | A textura `R8` do documento 04 | 1 leitura | Colisão "de graça" e coerente com o vento, porém grossa (3–4 m) |

Resposta ao contato:

```glsl
float h = textureLod(altura, uv(p.xz), 0.0).r;
if (p.y < h + raio) {
    vec3 n = normal_do_terreno(p.xz);
    p.y = h + raio;
    float vn = dot(v, n);
    if (vn < 0.0) v -= (1.0 + RESTITUICAO) * vn * n;      // restituição 0,1–0,3
    v -= ATRITO * (v - dot(v, n) * n);                     // atrito tangencial 0,2–0,6
    // se |v| < limiar e o vento local é fraco: marcar como "assentada" (para de integrar; vira decalque/entulho)
}
// SDF: d = texture(sdf, uvw(p)).r;  se d < raio: n = normalize(gradiente);  p += (raio - d) * n;  refletir como acima
```

Tunelamento: a 80 m/s e 60 Hz a partícula anda 1,3 m por passo. Paredes de SDF com menos de ~1,5 m de "espessura" serão atravessadas. Soluções: SDF sólido (casas preenchidas, não ocas), limitar o deslocamento por passo a ~1 voxel com subpassos só para partículas rápidas perto de superfícies, ou aceitar (com 100 mil partículas ninguém nota as que passam).

### d.3 Desenhar as partículas

| Opção | Como | Prós | Contras |
|---|---|---|---|
| **`MultiMesh` + textura de estado** (recomendada) | O compute grava posição/rotação numa textura (`Texture2DRD`, 1 texel por partícula). O `MultiMesh` tem transformações identidade; o shader de vértice lê `texelFetch(estado, ivec2(INSTANCE_ID % W, INSTANCE_ID / W), 0)` e monta a matriz | Zero cópia para a CPU; malhas reais (tábua, telha) com iluminação e sombra do Godot; funciona com o `RenderingDevice` principal | AABB do `MultiMesh` deve ser definido à mão (`custom_aabb`), senão é descartado pelo *culling*. Um `MultiMesh` por tipo de malha |
| `MultiMesh` com buffer escrito pelo compute | `RenderingServer.multimesh_get_buffer_rd_rid()` devolve o buffer do `MultiMesh` no `RenderingDevice`; o compute grava direto as transformações | Sem textura intermediária | API recente (commit de 11/2024); layout do buffer (12 floats de transformação + cor + custom, e dados de movimento) precisa ser respeitado; relatos de fórum mostram confusão com cópia do lado da CPU. **Testar no 4.8 antes de adotar** |
| **`GPUParticles3D` com shader de processo próprio** | Shader `particles` lê o vento em `sampler3D` (`Texture3DRD`) e aplica o arrasto; colisão pelos nós nativos (`GPUParticlesCollisionHeightField3D`, `SDF3D`, `Box3D`) | Menos código; colisão, trilhas, sub-emissores e ordenação prontos | Menos controle sobre emissão por evento e sobre a memória; `SDF3D` é **assado no editor e estático** (não acompanha a destruição); `HeightField3D` não representa saliências; partículas rápidas atravessam colisores finos (aumentar espessura ou `Fixed FPS`); o AABB de visibilidade precisa cobrir os colisores |
| Pontos/`quads` no raymarch | Poeira e fragmentos minúsculos entram como densidade no volume (documento 04, seção 8.2) | Sem geometria | Sem forma individual |

Sugestão: **`GPUParticles3D` no MVP** (1–2 dias para ter telhas e folhas voando no campo de vento com colisão no heightfield) e **compute próprio + `MultiMesh`** quando precisar de emissão por evento de destruição, colisão contra o vilarejo destruível e mais de ~50 mil partículas com malha.

### d.4 Força aerodinâmica nos corpos N2: três formas de amostrar o vento

O vento "vive" na GPU; o Jolt vive na CPU. Opções:

**Opção 1 — Reavaliar o modelo analítico na CPU (recomendada para começar).**
A camada A do documento 04 é uma função fechada. Escrevê-la duas vezes (GLSL e GDScript) com os **mesmos parâmetros** (posição do eixo, `R_c`, `V_max`, translação) e um teste de paridade.

- Prós: latência zero, determinístico, sem readback, funciona fora da caixa da grade.
- Contras: ignora o que a grade resolveu (abrigo atrás de casas, esteiras). Paliativo barato: fator de **abrigo** por *raycast* ou por consulta à lista de OBB contra o vento (`u *= 0,3` se há obstáculo a menos de ~2 alturas a barlavento).
- Custo: ~30–60 operações por corpo; 400 corpos a 30 Hz é desprezível.

**Opção 2 — Readback assíncrono de uma textura 3D reduzida.**
Um compute extra reduz o vento total (A + B) para uma grade pequena (ex.: 48×24×48 `RGBA16F` = 442 KB; ou 32×16×32 = 131 KB) e a CPU lê com `RenderingDevice.texture_get_data_async(textura, camada, callback)`; a CPU interpola trilinearmente no `PackedByteArray`.

- Prós: os corpos sentem obstáculos e turbulência resolvida.
- Contras: latência de alguns quadros (aceitável: o vento de larga escala muda devagar); decodificar meia precisão em GDScript (`decode_half`) por amostra × 8 vizinhos pesa — prefira `RGBA32F` na textura reduzida (`to_float32_array()` converte tudo de uma vez); resolução de ~10 m por célula, isto é, só a grande escala.
- **Risco conhecido:** há uma issue aberta no Godot (#105256) relatando `buffer_get_data_async` cujo *callback* não dispara com compute shaders. Não confirmei se afeta `texture_get_data_async` nem o 4.8. Plano B: `texture_get_data` síncrono na textura pequena, a cada 4–6 quadros (a versão síncrona trava a GPU até o dado chegar; medir).
- Lembrete: a simulação precisa estar no **`RenderingDevice` principal** (`RenderingServer.get_rendering_device()`, chamadas via `RenderingServer.call_on_render_thread`) para que as texturas sejam usáveis por materiais e partículas; recursos de um dispositivo local não são compartilháveis com o principal.

**Opção 3 — "Gather" na GPU: consultar só nos pontos dos corpos (melhor relação custo-benefício a médio prazo).**
A CPU envia um buffer com as posições dos corpos ativos (N × `vec4`); um compute minúsculo amostra o vento total (A + B, **sem** C) nesses pontos e grava N × `vec4`; a CPU lê esse buffer de volta (1.000 corpos = 16 KB).

- Prós: resolução total da grade exatamente onde interessa; leitura de volta mínima; dá para devolver junto pressão e gradiente de velocidade (para torque).
- Contras: 2–3 quadros de latência; mesma dependência da API de readback assíncrono. Mitigar a latência extrapolando: guardar `u` e usar a opção 1 para o **delta** de translação do tornado nesse intervalo.

**Tabela reduzida (variante da opção 1):** se o perfil analítico ficar caro ou vier de dados (ex.: perfis extraídos de uma simulação), pré-computar `v_r(r, z)`, `v_θ(r, z)`, `v_z(r, z)` e `Δp(r, z)` numa tabela 2D (64×32), usada como textura na GPU e como `PackedFloat32Array` na CPU com interpolação bilinear. Garante paridade perfeita entre os dois lados.

**Recomendação:** opção 1 (ou tabela) no MVP → opção 3 quando a camada B estiver madura. A opção 2 só se a 3 esbarrar em problemas de API.

### d.5 Aplicar a força: gerenciador único

```gdscript
# WindBodies.gd (autoload). Não há script por corpo.
var corpos: Array[RID] = []            # RIDs dos RigidBody3D ativos
var aero: Array[Dictionary] = []       # {cd_area: Vector3 (C_D·A por eixo local), massa, raio}
var fase := 0
const FATIAS := 2                      # cada corpo é reavaliado a cada 2 ticks; a força fica valendo no intervalo

func _physics_process(_dt: float) -> void:
    for i in range(fase, corpos.size(), FATIAS):
        var rid := corpos[i]
        var st := PhysicsServer3D.body_get_direct_state(rid)
        if st == null or st.sleeping:
            continue
        var xf := st.transform
        var u := Wind.amostrar(xf.origin)                 # opção 1, 2 ou 3
        var rel := u - st.linear_velocity
        var vmod := rel.length()
        if vmod < 5.0:                                    # zona morta: deixa o corpo assentar e dormir
            PhysicsServer3D.body_set_constant_force(rid, Vector3.ZERO)
            continue
        # área efetiva: projeta a direção do vento nos eixos locais (placa de lado ≠ placa de frente)
        var d_local := xf.basis.inverse() * (rel / vmod)
        var cda: float = abs(d_local.x) * aero[i].cd_area.x + abs(d_local.y) * aero[i].cd_area.y + abs(d_local.z) * aero[i].cd_area.z
        var f := 0.5 * 1.2 * cda * vmod * rel
        f = f.limit_length(aero[i].massa * 150.0)         # teto de aceleração: evita explosão numérica
        PhysicsServer3D.body_set_constant_force(rid, f)   # força constante: persiste até a próxima atualização
    fase = (fase + 1) % FATIAS
```

Notas:

- `body_set_constant_force` mantém a força entre atualizações, o que permite o rodízio (metade dos corpos por *tick*) sem a força "piscar". Alternativa equivalente: `body_apply_central_force` todo *tick* com o valor guardado.
- **Torque:** sem ele as placas voam como tijolos. Barato e convincente: aplicar a força num ponto deslocado do centro de massa (`body_apply_force` com offset ≈ 0,1–0,25 do comprimento, na direção do bordo de ataque) e/ou somar torque ∝ vorticidade local (`½ ∇×u`, que no vórtice analítico tem forma fechada). Com amortecimento angular moderado (`angular_damp` 0,5–1,5).
- **Estabilidade:** o arrasto quadrático com corpos leves (alto `C_D·A/m`) é rígido. Usar o teto de aceleração acima ou a forma semi-implícita `Δv = rel · s / (1 + s)`, `s = ½ρ·C_D·A/m·|rel|·dt`, aplicada como impulso.
- **Sustentação de placas:** `F_L ≈ ½ρ·C_L·A·|rel|²` perpendicular a `rel`, no plano que contém a normal da placa, com `C_L ≈ sen(2α)` (α = ângulo de ataque). É o que faz telhas e chapas "planarem". Opcional no MVP.
- Com script por corpo (`_integrate_forces`) o resultado físico é o mesmo; a diferença é o custo de N chamadas de função virtual em GDScript. Reservar `_integrate_forces` para poucos objetos especiais (veículo do jogador).
- **Jogador e veículo:** mesma função `Wind.amostrar`, com área e `C_D` próprios; expor `q` e `Δp` para áudio, câmera tremendo e HUD.

### d.6 Fluxo completo de um quadro

```
[render thread / GPU]
  1. atualizar parâmetros do tornado (uniform buffer)            ← CPU
  2. passo do solver de vento (documento 04)
  3. gather: amostrar vento nas posições dos corpos N2            → buffer para readback assíncrono
  4. passo das partículas N3 (vento + colisão) + eventos de emissão ← CPU
  5. volume de sombra + raymarch (CompositorEffect)
[main thread / CPU, tick de física]
  6. WindBodies: aplicar forças nos N2 (dados do gather de 2–3 quadros atrás, ou modelo analítico)
  7. Estruturas: avaliar 2–4 construções (grafo de suporte, dano por tensão)
  8. quebras → criar ilhas (pool de corpos), emitir eventos N3, atualizar lista de OBB (vento e SDF)
  9. rebaixamentos: N2 parado/longe → congelar, remover ou virar N3
```

---

## Fontes

**Godot e Jolt**
- "Using Jolt Physics" (diferenças, configurações, limitações): https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html
- `PhysicsDirectBodyState3D`: https://docs.godotengine.org/en/stable/classes/class_physicsdirectbodystate3d.html
- `RenderingDevice` (inclui `texture_get_data_async` e `buffer_get_data_async`): https://docs.godotengine.org/en/4.4/classes/class_renderingdevice.html
- Issue #105256, "Compute shaders with `buffer_get_data_async` not working" (aberta em 01/12/2026): https://github.com/godotengine/godot/issues/105256
- Fórum, `BufferGetDataAsync` não executa: https://forum.godotengine.org/t/buffergetdataasync-not-executing/135711
- Fórum, `MultiMesh` atualizado por compute e `multimesh_get_buffer_rd_rid`: https://forum.godotengine.org/t/multimesh-instance-get-transform-not-updating-when-buffer-updated-in-compute-shader/116825
- Fórum, recursos de `RenderingDevice` local não são compartilháveis com o principal: https://forum.godotengine.org/t/how-to-move-buffer-created-from-local-renderingdevice-to-the-main-renderingdevice/131114
- Colisão de partículas 3D: https://docs.godotengine.org/en/stable/tutorials/3d/particles/collision.html
- `GPUParticlesCollisionHeightField3D`: https://docs.godotengine.org/en/stable/classes/class_gpuparticlescollisionheightfield3d.html
- `Texture3DRD`: https://docs.godotengine.org/en/stable/classes/class_texture3drd.html
- "Using MultiMesh": https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html
- Jolt Physics (MIT): https://github.com/jrouwe/JoltPhysics ; documentação: https://jrouwe.github.io/JoltPhysics/ ; `PerformanceTest`: https://github.com/jrouwe/JoltPhysics/blob/master/Docs/PerformanceTest.md
- Relato de fórum com milhares de entidades no Jolt: https://forum.godotengine.org/t/megodotnk-kinda/129397
- Comparativo de motores de física (terceiros): https://forum.godotengine.org/t/physics-engine-comparison-rapier-vs-godot-vs-box2d-3d-vs-jolt/142786 e https://godot.rapier.rs/docs/documentation/performance

**Destruição**
- NVIDIA Blast, solver de tensão (`NvBlastExtStress`): https://nvidia-omniverse.github.io/PhysX/blast/docs/api/extensions/ext_stress.html e https://docs.nvidia.com/gameworks/content/gameworkslibrary/blast/1.1/api_docs/files/pageextstress.html
- Blast, introdução e API de baixo nível (chunks, bonds, grafo de suporte, atores): https://docs.nvidia.com/gameworks/content/gameworkslibrary/blast/1.1/api_docs/files/pageintroduction.html e https://docs.nvidia.com/gameworks/content/gameworkslibrary/blast/1.1/api_docs/files/pagellapi.html
- Blast 5.x no repositório PhysX (BSD-3-Clause): https://github.com/NVIDIA-Omniverse/PhysX
- Unreal Chaos Destruction: https://dev.epicgames.com/documentation/en-us/unreal-engine/chaos-destruction-in-unreal-engine
- GlueAddon (grafo de cola com âncoras, Godot 3.x, MIT): https://github.com/Riordan-DC/GlueAddon
- VoronoiShatter (MIT): https://github.com/robertvaradan/voronoishatter
- godot-destruction-plugin (MIT): https://github.com/Jummit/godot-destruction-plugin
- Blender Cell Fracture: https://extensions.blender.org/add-ons/cell-fracture/

**Vento, cargas e detritos**
- Holmes, Baker, Tamura, "Tachikawa number: A proposal": https://research.birmingham.ac.uk/en/publications/tachikawa-number-a-proposal/
- Kaye (Clemson), "Windborne debris hazards" (critério de início de movimento, tipos compacto/chapa/barra): https://cecas.clemson.edu/~nbkaye/?p=136
- Estudo numérico de detritos em vórtice tipo tornado: https://e-space.mmu.ac.uk/634398
- Escala EF, indicadores de dano para residências de 1–2 famílias (SPC/NOAA): https://www.spc.noaa.gov/efscale/2.html
- TwisterForge (tornado que arranca infraestrutura e transporta detritos; sem acoplamento de duas vias): https://doi.org/10.1145/3677388.3696335

## Não confirmado neste documento

- **Quantos `RigidBody3D` ativos o Jolt aguenta a 60 fps no Godot 4.8 nesta máquina:** não há número oficial; as faixas da seção c.2 são estimativas. Rodar a cena de teste descrita.
- **Coeficientes de pressão e resistências de ligação** (tabelas a.1 e b.3): valores típicos de engenharia de vento e ordens de grandeza para jogo, **não conferidos contra norma** (ASCE 7 ou equivalente) nesta pesquisa.
- **Velocidades por grau de dano da escala EF** (seção a.2): citadas de memória; conferir na página do SPC.
- **Fórmula exata do número de Tachikawa** `K = ρU²A/(2mg)`: é a forma usual, mas as fontes abertas consultadas confirmam apenas a definição (razão entre força aerodinâmica e peso) e o critério `K ≈ 1`, não a expressão.
- **`texture_get_data_async` em textura 3D no Godot 4.8** (formato do retorno, latência real, se sofre do problema da issue #105256): não testado.
- **`multimesh_get_buffer_rd_rid`**: existe (commit de 11/2024), mas o layout do buffer e o comportamento com interpolação/vetores de movimento não foram verificados.
- Nomes e valores padrão exatos das configurações `limits/*` do Jolt no Godot 4.8: conferir no editor.
- Detalhes dos limites elástico/fatal do `ExtStressSolverSettings` do Blast 5.x: descritos a partir da documentação 1.1 e do conhecimento geral da API; conferir os cabeçalhos em `blast/include/extensions/stress`.
- A API `PhysicsServer3D.body_set_constant_force` e o custo real do laço em GDScript para centenas de corpos: validar no 4.8.
