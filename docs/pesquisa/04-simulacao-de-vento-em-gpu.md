# 04 — Simulação de vento e tornado em GPU (estado da arte e receita prática)

> Pesquisa feita em 01/12/2026. Alvo: Godot 4.8, GDScript + compute shaders GLSL via `RenderingDevice`, Vulkan Forward+, RTX 4060 Laptop (8 GB), 60 fps.
> Contexto: já existe no projeto irmão um solver euleriano em grade 3D (MAC, advecção MacCormack, Jacobi de pressão, confinamento de vorticidade, raymarch em `CompositorEffect`). Este documento diz o que reaproveitar e o que muda quando o assunto é **vento de tornado**.
>
> Convenção: onde aparece **[estimativa]**, o número é uma conta de ordem de grandeza minha, não um dado medido nem citado. Medir antes de confiar.

## 1. Resumo da recomendação

1. **Não simule o tornado "do zero"** (gênese a partir de uma supercélula). Isso é trabalho de supercomputador (seção 7.1). Em tempo real, o tornado é **imposto**.
2. Use um **híbrido em três camadas**:
   - **Camada A — campo analítico** (vórtice de Burgers–Rott ou Sullivan, eixo curvo opcional): barato, controlável, avaliável tanto na GPU quanto na CPU. É a "verdade" de larga escala e a fonte do vento para os corpos rígidos.
   - **Camada B — solver euleriano em grade** (o que já existe), numa caixa que **acompanha o tornado**, usado para o que o campo analítico não sabe fazer: desviar das casas, criar esteiras e recirculação, carregar poeira/detritos finos e umidade. O solver é **forçado** em direção à camada A (seção 4).
   - **Camada C — turbulência procedural** (curl-noise de Bridson) somada na hora de advectar partículas e de renderizar, para detalhe abaixo do tamanho da célula.
3. Grade recomendada para começar: **128×64×128**, célula de 3 a 4 m (caixa de ~450×225×450 m). Subir para **160×80×160** ou **192×96×192** só depois de medir. Memória não é o limite (seção 6); o limite é tempo de GPU dividido com o raymarch.
4. Lattice Boltzmann é uma alternativa real para vento com obstáculos, mas **não vale trocar** o solver que já funciona (seção 3.2).

## 2. Modelos analíticos de vórtice (camada A)

Coordenadas cilíndricas em torno do eixo do tornado: `r` (distância ao eixo), `z` (altura), componentes `(v_r, v_θ, v_z)`.

### 2.1 Rankine (o mais simples)

```
v_θ(r) = V_max · r / R_c          se r ≤ R_c   (núcleo em rotação de corpo rígido)
v_θ(r) = V_max · R_c / r          se r > R_c   (vórtice potencial)
```

Queda de pressão (equilíbrio ciclostrófico, `dp/dr = ρ v_θ² / r`):

```
p(r) = p_∞ − ρ V_max² · (1 − r² / (2 R_c²))     r ≤ R_c
p(r) = p_∞ − ρ V_max² · R_c² / (2 r²)           r > R_c
Δp no eixo = ρ V_max²       (ex.: V_max = 70 m/s, ρ = 1,2 → ~59 hPa)
```

Limitação: não tem escoamento radial nem vertical; o bico em `r = R_c` é irreal.

### 2.2 Burgers–Rott (uma célula: sobe no centro)

Solução exata de Navier–Stokes com estiramento axial `a` [1/s] e circulação `Γ` [m²/s]:

```
v_r = −a · r
v_z = 2 · a · z
v_θ = Γ / (2π r) · (1 − exp(−a r² / (2ν)))
```

- Raio do vento máximo: `R_c ≈ 1,585 · sqrt(ν / a)`; `V_max ≈ 0,715 · Γ / (2π R_c)`.
- Em jogo, `ν` não é a viscosidade do ar: é uma **viscosidade turbulenta efetiva** usada como botão para acertar `R_c`. Na prática escolha `R_c` e `V_max` e derive `Γ` e `ν`.
- `v_r` e `v_z` crescem sem limite com `r` e `z`: multiplique por uma janela (ex.: `exp(−(r/R_out)²)` e saturação em `z`), aceitando que o resultado deixa de ser livre de divergência — a projeção de pressão da camada B corrige.

### 2.3 Sullivan (duas células: desce no centro, sobe num anel)

É o tornado largo, com "olho" e subvórtices:

```
x     = a r² / (2ν)
v_r   = −a r + (6ν / r) · (1 − e^(−x))
v_z   = 2 a z · (1 − 3 e^(−x))
v_θ   = Γ / (2π r) · H(x) / H(∞)
H(x)  = ∫₀ˣ exp( −t + 3 ∫₀ᵗ (1 − e^(−s)) / s ds ) dt        H(∞) ≈ 37,905
```

Pré-compute `H(x)/H(∞)` numa tabela 1D (textura de 256 amostras) e use nos dois lados (GLSL e GDScript).

### 2.4 Vatistas (perfil tangencial liso, um parâmetro)

```
v_θ(r) = V_max · (r / R_c) / (1 + (r / R_c)^(2n))^(1/n)
```

`n = 1` dá um núcleo bem suave; `n = 2` fica muito perto do Burgers–Rott; `n → ∞` vira Rankine. Bom para o MVP: uma linha de código.

### 2.5 Camada limite junto ao solo (o que faz o estrago)

Perto do chão o atrito quebra o equilíbrio ciclostrófico e o ar **converge** para o eixo: o vento radial de entrada e o jato vertical no "canto" (corner flow) são mais fortes entre ~5 e 50 m de altura. Aproximação barata para a camada A:

```
h_bl      = 0,3 a 0,5 · R_c                         # espessura da camada de entrada
f(z)      = (z / h_bl) · exp(1 − z / h_bl)          # pico em z = h_bl, zero no chão
v_r      += −k_in · v_θ(r) · f(z)                   # k_in ~ 0,3 a 0,6
v_θ      *=  1 − exp(−z / z0)                       # atrito: z0 ~ 2 a 5 m
```

O `v_z` correspondente sai da continuidade; se a camada B estiver ligada, deixe a projeção calcular.

### 2.6 Eixo curvo e translação

- Translação: some a velocidade do tornado `U_t` (10 a 20 m/s típico) ao campo. O lado direito do deslocamento (hemisfério norte, rotação anti-horária) fica com `V_max + U_t`.
- Eixo curvo (tornado "corda"): represente o eixo como uma polilinha `C(s)`; para cada ponto, ache o ponto mais próximo do eixo, monte o referencial local (tangente, normal, binormal) e avalie o modelo 2.2–2.4 nesse referencial. É exatamente o que o **TwisterForge** faz (seção 7.2), com o eixo tratado como filamento de vórtice.

## 3. Famílias de solver

### 3.1 Euleriano em grade (o que já temos)

| Componente | Estado da arte prático | Observação para tornado |
|---|---|---|
| Advecção | Semi-Lagrangiana (Stam 1999) é incondicionalmente estável e muito dissipativa. **MacCormack** (Selle et al. 2008) e **BFECC** recuperam 2ª ordem com 2–3 passos semi-Lagrangianos. | Rotação forte é o pior caso para dissipação numérica: o vórtice "derrete". MacCormack com limitador (clamp nos 8 vizinhos) é obrigatório; o forçamento da seção 4 repõe o resto. |
| Grade | **MAC** (velocidades nas faces) evita o modo xadrez de pressão e dá projeção exata. Colocalizada é mais simples (uma textura RGBA) e é o que o GPU Gems 3 cap. 30 usa. | Manter MAC. |
| Pressão | **Jacobi**: trivial em compute, converge devagar (erro de baixa frequência sobra). **Red-black Gauss–Seidel/SOR**: ~2× mais rápido por iteração útil, com ω ≈ 1,7–1,9; exige dois dispatches (ou paridade no shader). **Multigrid** (V-cycle): convergência independente da resolução, mais código (restrição, prolongamento, contorno em cada nível). | Em 128×64×128, 20–30 Jacobi com *warm start* (reusar a pressão do quadro anterior) bastam visualmente. Acima de ~192³ equivalentes, multigrid passa a compensar. |
| Turbulência | **Confinamento de vorticidade** (Fedkiw et al. 2001) reinjeta rotação pequena; **partículas de vórtice** (Selle et al. 2005) fazem o mesmo de forma localizada; **IVOCK** (Zhang, Bridson, Greif 2015) corrige a vorticidade perdida na advecção. | Cuidado: confinamento alto + forçamento do tornado = instabilidade. Comece com ε pequeno e aumente. |
| Subgrade | **Wavelet turbulence** (Kim et al. 2008): sintetiza detalhe de alta frequência sobre uma simulação grossa, seguindo o espectro de Kolmogorov. | Em tempo real, o equivalente barato é curl-noise advectado (seção 5). |

Passo CFL: com `V_max = 100 m/s` e `Δx = 3,5 m`, um quadro de 1/60 s desloca o ar ~0,5 célula. Dá para rodar **1 passo por quadro** até uns 150–200 m/s sem subpassos, o que é confortável.

### 3.2 Lattice Boltzmann (LBM) em GPU

- **Como funciona:** em vez de velocidade e pressão, cada célula guarda 19 populações `f_i` (D3Q19). Dois passos locais por iteração: *colisão* (relaxa para o equilíbrio) e *propagação* (copia para o vizinho). **Não há equação de Poisson**: pressão sai da densidade. Obstáculos são *bounce-back* (uma linha de shader).
- **FluidX3D** (Moritz Lehmann, `ProjectPhysX/FluidX3D`, C++/OpenCL) é a referência de desempenho. Do README e dos artigos: D3Q19 por padrão; **55 bytes por célula** com compressão FP16 e *Esoteric-Pull* (streaming in-place, sem segundo buffer), contra 93 bytes em FP32 puro. Isso dá, no papel, ~145 milhões de células em 8 GB.
- **Licença do FluidX3D (lida no `LICENSE.md` em 01/12/2026): não é open source.** Uso gratuito apenas para pesquisa pública, educação e uso pessoal; **proíbe uso comercial**, uso militar e **treinar modelos de IA com o código**; exige publicar o código alterado se binários ou resultados forem publicados. Conclusão prática: **não copiar nem portar código do FluidX3D**. Aprender com os *artigos* (Esoteric-Pull, FP16) e com o README é o caminho seguro.
- **O que dá para aprender:** (1) layout de memória: estrutura de arrays e streaming in-place; (2) meia precisão para as populações com deslocamento em torno do equilíbrio; (3) contornos por *bounce-back* com sólidos móveis; (4) modelo de subgrade Smagorinsky–Lilly para manter estável em Reynolds alto; (5) raymarch direto na memória da simulação.
- **Limite que importa para tornado: número de Mach da grade.** O LBM só é válido com `u_lattice = u · Δt / Δx ≲ 0,1–0,2`. Com `u = 100 m/s` e `Δx = 3,5 m`: `Δt ≲ 0,005 s`, isto é, **3 a 6 passos de LBM por quadro**, contra 1 do solver euleriano. Cada passo é barato, mas a vantagem "sem Poisson" encolhe.
- **Em Godot:** existe prova de conceito com licença MIT, `Marko534/godot-fluidsim-lbm` (D3Q19, colisão TRT, 64×32×64, `RenderingDevice`, vento numa `Texture3D` consumida por shaders de material e de partículas, sem readback). É a melhor leitura para ver LBM dentro do Godot.
- **Veredito:** LBM seria a escolha se partíssemos do zero e o foco fosse só vento em torno de obstáculos. Como o solver euleriano MAC já existe, está validado e roda 1 passo por quadro, **manter o euleriano**.

### 3.3 Partículas e filamentos de vórtice (Lagrangiano)

- **Ideia:** guardar vorticidade, não velocidade. A velocidade em qualquer ponto vem da lei de Biot–Savart somando a contribuição de cada elemento:

```
u(x) = Σ_j  (Γ_j / 4π) · (t_j × (x − x_j)) / (|x − x_j|² + δ²)^(3/2) · ℓ_j
```

  (`t_j` tangente do segmento, `ℓ_j` comprimento, `δ` raio de regularização do núcleo).
- **Vantagens:** zero dissipação numérica (o vórtice nunca "derrete"), domínio infinito, custo proporcional ao número de elementos e não ao volume. Um tornado inteiro são **dezenas de segmentos**.
- **Desvantagens:** obstáculos são difíceis (precisa de painéis ou de imagem espelhada), custo O(N·M) para amostrar em muitos pontos, estiramento de vórtice instável sem cuidado.
- **Referências:** Angelidis e Neyret 2005 (fumaça com primitivas de filamento); Weißmann e Pinkall 2010 (fumaça baseada em filamentos); Selle et al. 2005 (partículas de vórtice acopladas a uma grade); TwisterForge 2024 (o eixo do tornado é um filamento; ver 7.2).
- **Uso recomendado aqui:** o **eixo do tornado como filamento** (10–30 segmentos) que se move por auto-indução (aproximação de indução local, `∂C/∂t ∝ κ · b`, curvatura vezes binormal) mais o vento ambiente; o chão entra por **filamento-imagem espelhado** em `z < 0`, o que garante `v_z = 0` no solo. Subvórtices de sucção: 2–6 filamentos curtos orbitando em `r ≈ R_c`.

### 3.4 Híbrido (recomendado)

```
u_total(x) = u_analítico(x)            # camada A: filamento + perfil Burgers/Sullivan
           + u_grade(x)                # camada B: perturbação resolvida (obstáculos, esteiras)
           + u_curl(x, t)              # camada C: detalhe procedural, só para partículas/render
```

Duas formas de ligar A e B:

1. **Forçamento (nudging)** — a grade resolve a velocidade total e é empurrada para o alvo analítico. Simples, robusto. É a receita da seção 4.2.
2. **Decomposição** — a grade resolve só a perturbação `u'`, com `u_A` como escoamento de fundo: a advecção usa `u_A + u'`, e o contorno nos sólidos vira `u'·n = −u_A·n`. Mais elegante (a grade não precisa sustentar o vórtice), porém exige mexer na advecção e nos contornos. Deixar para uma segunda fase.

## 4. Como impor um tornado num solver de grade

### 4.1 Câmara de Ward (condição de contorno)

É o aparato clássico de laboratório: uma camada de entrada baixa onde o ar entra radialmente **com rotação**, uma região de convergência e um **exaustor no topo**. Parâmetros:

- **Razão de swirl:** `S = r₀ Γ / (2 Q h) = tan(θ) / (2a)`, onde `Γ` é a circulação na borda da entrada, `Q` a vazão por unidade de altura, `h` a altura da camada de entrada, `r₀` o raio do updraft, `a = h / r₀` a razão de aspecto e `θ` o ângulo do vento de entrada em relação à direção radial. (A segunda forma segue da primeira com `Γ = 2π r₀ v_θ` e `Q = 2π r₀ v_r`.)
- **Regimes** (os limiares variam com a geometria da câmara; a literatura relata toque no solo entre S ≈ 0,3 e 0,5):

| S | Estrutura |
|---|---|
| < ~0,2 | jato sem vórtice concentrado no chão |
| ~0,2–0,4 | vórtice de **uma célula**, laminar embaixo, com *vortex breakdown* no alto |
| ~0,45 | o *breakdown* chega ao solo: ventos mais fortes rente ao chão |
| ~0,5–1 | **duas células**: descendente no eixo, ascendente num anel |
| > ~1 | **múltiplos vórtices** (subvórtices de sucção girando em torno do centro) |

Tradução para a grade (caixa retangular, eixo Y para cima):

```
# Faces laterais, apenas nas células com y < h (camada de entrada):
u_r = −U_in                        # entrada radial
u_θ = 2 · S · (h / r₀) · U_in      # componente tangencial que define o swirl
# Faces laterais com y ≥ h: parede livre (gradiente zero) ou parede sólida
# Topo: saída — pressão fixa (Dirichlet p = 0) num disco de raio r₀, parede no resto
# Chão: não-deslizamento (ou deslizamento parcial com rugosidade)
```

Para forçar o updraft sem depender do contorno, use um **termo fonte na divergência**: na projeção, resolva `∇²p = (∇·u − s) / Δt`, com `s < 0` (sumidouro) num disco no alto da caixa. O solver "suga" ar ali e o Poisson distribui a entrada pelas laterais abertas.

Ding e Wan (2005) fizeram tornado em computação gráfica exatamente assim: Navier–Stokes incompressível com contornos de entrada cisalhante nas faces verticais (baseados em Trapp e Fiedler), sem assumir simetria axial, e partículas para dar volume e cor ao funil.

**Problema prático da câmara de Ward num jogo:** o vórtice se forma onde a dinâmica quiser, demora dezenas de segundos para organizar e não obedece ao designer. Serve como modo "laboratório"; para o jogo, use 4.2.

### 4.2 Forçamento por campo-alvo (recomendado)

Depois da advecção e antes da projeção:

```glsl
// u_alvo = camada A avaliada no centro da face (mesma função usada na CPU)
float w = k_forca * mascara(r, y);          // k ~ 2 a 8 [1/s]
u += dt * w * (u_alvo - u);                 // relaxação de primeira ordem
// forma incondicionalmente estável: u = mix(u, u_alvo, 1.0 - exp(-w * dt));
```

- `mascara`: 1 dentro de `r < 2–3·R_c`, caindo suavemente a ~0,1 fora; **zero dentro e a ~2 células dos obstáculos**, para a grade ficar livre de criar esteiras e recirculação atrás das casas.
- `k_forca` é o botão "obediência × liberdade": alto = tornado idêntico ao analítico; baixo = mais caótico, mais sujeito a dissipar.
- Variante que preserva melhor a turbulência: forçar só a **vorticidade axial** (`ω_y` em direção a `ω_alvo`) ou só o **momento angular** (`r · v_θ`), deixando `v_r` e `v_y` para o solver. Custa um rotacional a mais por passo.

### 4.3 Domínio que anda com o tornado

A caixa da simulação segue o eixo do tornado em passos inteiros de célula:

```
deslocamento = floor((pos_tornado − origem_grade) / Δx)
se deslocamento ≠ 0:
    desloca todos os campos por −deslocamento células (um dispatch de cópia com offset)
    células novas que entram: inicializa com u_alvo
    re-voxeliza os obstáculos (seção 4.4)
```

Mover só em múltiplos de célula evita borrar o campo por interpolação.

### 4.4 Obstáculos (casas) e acoplamento

**Voxelização barata.** Mantenha uma textura 3D `R8` de ocupação (0 = ar, 1 = sólido) e, se quiser sólidos móveis, uma `RGBA16F` com a velocidade do sólido.

```
# Opção 1 (recomendada): lista de caixas orientadas (OBB)
buffer obbs[N] = { centro, semi-eixos, base ortonormal }     # N ≤ ~512 (paredes, telhados, peças grandes)
para cada célula: ocupado = any( ponto_dentro_obb(centro_célula, obb_i) )
# Só refazer quando a grade andar ou quando uma peça descolar. Com grade de aceleração 2D (bins em XZ) o custo fica irrelevante.

# Opção 2: câmera ortográfica de cima → heightfield (basta para casas sem vãos)
# Opção 3: SDF 3D pré-assado por casa, composto com min() — mais preciso, mais memória
```

**Contorno de sólido na grade MAC:**

```
advecção:    se a célula de origem do backtrace é sólida → usar a velocidade do sólido (ou zero)
projeção:    na iteração de Jacobi, vizinho sólido → usar p do centro (Neumann, ∂p/∂n = 0)
divergência: face encostada em sólido → usar u_sólido · n no lugar de u
pós:         zerar a componente normal nas faces de sólido
```

É o esquema do capítulo 30 do GPU Gems 3 (Crane, Llamas, Tariq), incluindo voxelização de objetos em movimento. Para contornos sub-célula (paredes inclinadas sem "escadinha"), a referência é Batty, Bertails e Bridson 2007 (frações de volume nas faces); provavelmente desnecessário para este jogo.

**Acoplamento de duas vias, barato:**

| Direção | Como | Custo |
|---|---|---|
| Vento → corpo | arrasto por corpo (ver documento 06) | CPU, por corpo ativo |
| Corpo grande → vento | re-voxelizar a ocupação quando a peça descola ou cai | um dispatch, esporádico |
| Detritos finos → vento | campo escalar de "carga de detritos" `d`; aplicar freio `u *= 1 / (1 + c·d·dt)` e empuxo negativo `−g·d` | um termo no shader de forças |
| Casa destruída → vento | apagar o OBB da lista: o vento passa a atravessar o vão | grátis |

Acoplamento rígido-fluido de verdade (pressão integrada na superfície do corpo, como Batty 2007) **não vale o custo aqui**: os corpos são menores que uma célula.

## 5. Turbulência procedural: curl-noise (camada C)

Bridson, Hourihan e Nordenstam (2007): tome um potencial vetorial `ψ(x, t)` feito de ruído e defina `u = ∇ × ψ`. O rotacional de qualquer campo é **livre de divergência** por construção, então as partículas não se acumulam nem abrem buracos.

```glsl
vec3 curl_noise(vec3 p, float t) {
    const float e = 0.1;                       // passo da diferença finita (em unidades de ruído)
    vec3 dx = vec3(e, 0, 0), dy = vec3(0, e, 0), dz = vec3(0, 0, e);
    vec3 px0 = psi(p - dx, t), px1 = psi(p + dx, t);   // psi: 3 canais de ruído (textura 3D ou simplex)
    vec3 py0 = psi(p - dy, t), py1 = psi(p + dy, t);
    vec3 pz0 = psi(p - dz, t), pz1 = psi(p + dz, t);
    return vec3((py1.z - py0.z) - (pz1.y - pz0.y),
                (pz1.x - pz0.x) - (px1.z - px0.z),
                (px1.y - px0.y) - (py1.x - py0.x)) / (2.0 * e);
}
```

Dicas práticas:

- **Modular perto de sólidos:** multiplique `ψ` por uma rampa da distância ao sólido (`smoothstep(0, d0, sdf)`); o campo resultante contorna o obstáculo sem atravessá-lo (é a contribuição central do artigo).
- **Escalar pela energia local:** amplitude ∝ `|u_grade|` ou ∝ cisalhamento, para a turbulência aparecer na parede do funil e não no ar parado.
- **Oitavas de Kolmogorov:** amplitude ∝ `escala^(1/3)` por oitava; 2–3 oitavas bastam.
- **Pré-assar** `ψ` numa textura 3D 64³ `RGBA16F` tileável e rolar o offset no tempo: 6 leituras de textura por partícula em vez de 6 avaliações de simplex.
- Onde usar: advecção das partículas de detrito e poeira, distorção da coordenada de amostragem da densidade no raymarch (dá "fiapos" no funil). **Não** somar à grade nem à força dos corpos rígidos grandes (vira tremedeira).

## 6. Orçamento: resolução de grade para 8 GB e 60 fps

Memória por célula num solver MAC típico em meia precisão:

| Campo | Formato | Bytes |
|---|---|---|
| Velocidade (ping-pong) | 2 × RGBA16F | 16 |
| Pressão (ping-pong) | 2 × R16F (ou R32F) | 4 (8) |
| Divergência | R16F | 2 |
| Escalares: umidade/condensado, poeira, detritos, temperatura (ping-pong) | 2 × RGBA16F | 16 |
| Ocupação + velocidade do sólido | R8 + RGBA16F | 9 |
| Vorticidade (temporário) | RGBA16F | 8 |
| **Total** | | **~55–60** |

| Grade | Células | VRAM (~60 B/célula) | Δx para caixa de 450 m | Custo relativo |
|---|---|---|---|---|
| 96×48×96 | 0,44 M | ~27 MB | 4,7 m | 0,4× |
| **128×64×128** | **1,05 M** | **~63 MB** | **3,5 m** | **1×** |
| 160×80×160 | 2,05 M | ~123 MB | 2,8 m | 2× |
| 192×96×192 | 3,54 M | ~212 MB | 2,3 m | 3,4× |
| 256×128×256 | 8,39 M | ~503 MB | 1,8 m | 8× |

Leitura: **8 GB não é a restrição** — até 256×128×256 cabe com folga. A restrição é o tempo de quadro de 16,6 ms, dividido aproximadamente assim **[estimativa, a medir]**:

| Fatia | Alvo |
|---|---|
| Solver (advecção MacCormack + forças + 20–30 Jacobi + projeção) | ≤ 3–4 ms |
| Raymarch volumétrico em meia resolução + composição | ≤ 4–5 ms |
| Partículas de detrito em compute (100–300 mil) | ≤ 1–2 ms |
| Cena raster (vilarejo, sombras, pós) | ≤ 5 ms |
| Física Jolt e GDScript (CPU, em paralelo) | ≤ 6–8 ms de CPU |

Regras de bolso:

- Comece em **128×64×128** e meça com `RenderingDevice.get_captured_timestamp_*` (ou o profiler visual do Godot) antes de subir.
- O custo do Poisson é `iterações × células`. Dobrar a resolução linear multiplica as células por 8 **e** pede mais iterações de Jacobi. É aí que multigrid ou red-black SOR entram.
- Se faltar tempo: rode o solver a **30 Hz** e interpole a velocidade para partículas e render; o vento de larga escala muda devagar.
- O detalhe visível vem da camada C e do raymarch, não da grade. Não persiga resolução de grade para "ficar bonito".

## 7. Trabalhos de referência

### 7.1 Simulação científica: Leigh Orf e o CM1

- **CM1** (Cloud Model 1, George Bryan, NCAR) é um modelo atmosférico não hidrostático, compressível, com microfísica de nuvens, usado para tempestades idealizadas.
- Leigh Orf (UW–Madison/CIMSS) simulou supercélulas com tornado EF5 no supercomputador Blue Waters. A rodada de 2019–2020 usou grade **isotrópica de 10 m, 11.200 × 11.200 × 2.000 pontos (~251 bilhões de células)**; o subdomínio salvo com o ciclo de vida do tornado tem ~270 TB, com saída a cada 0,2 s. Achados visuais relevantes: muitos "minitornados" que se fundem na gênese, e a *streamwise vorticity current* alimentando o updraft.
- **O que aproveitar:** os vídeos (em orf.media) são a melhor referência visual de estrutura — forma do funil, subvórtices, cauda de nuvem, entrada de ar rente ao chão. **O que não aproveitar:** o método. São ~5 ordens de grandeza além do nosso orçamento de células, sem falar na microfísica.

### 7.2 Computação gráfica

| Trabalho | Método | O que aproveitar |
|---|---|---|
| **Ding e Wan, "Physically-Based Simulation of Tornadoes"** (VRIPHYS 2005; dissertação de Ding na Univ. de Waterloo) | Navier–Stokes incompressível 3D; rotação e subida geradas por **condições de contorno** de entrada cisalhante; partículas para o volume do funil e detritos girando na base; render volumétrico | A ideia de gerar o tornado só pelo contorno (seção 4.1) e de usar partículas para a forma irregular |
| **Liu, Wang, Gong, Peng, "Real time simulation of a tornado"** (The Visual Computer 23, 2007) | Modelo **de dois fluidos** com média de Reynolds: vento (RANS) + **poeira como fluido contínuo** não viscoso; solver na GPU para tempo real | A poeira como segundo campo acoplado ao vento, em vez de só partículas |
| **Liu et al., "Simulation of atmospheric binary mixtures based on two-fluid model"** (Graphical Models 70, 2008) | Estende para tornado e tempestade de areia; adiciona **espalhamento múltiplo** no render | Tratamento do meio participante |
| **Amador Herrera et al., "Cyclogenesis: Simulating Hurricanes and Tornadoes"** (ACM TOG 43(4), SIGGRAPH 2024) | Microfísica com várias fases de água acoplada a um solver de fluido; reproduz furacões (olho) e tornados; validação com dados do Katrina. Código parcial: `AgrosAmad/CycloCore` (MPL-2.0) | Parametrização da atmosfera de fundo, empuxo/temperatura de vapor e nuvem, interação poeira–vento. É física demais para o nosso MVP, mas é a referência atual |
| **Chen, Gain, Chomaz, Cani, "TwisterForge"** (MIG 2024) | **Sem solver.** Eixo = filamento de vórtice (Biot–Savart + indução local + vento ambiente; chão por filamento espelhado). Em volta, perfil de funil definido pela **função de corrente de Stokes** desenhada pelo usuário com splines (funil = nível zero de ψ). Partículas advectadas no campo fechado; refinamento, turbulência, corpos rígidos e render no Houdini. **< 30 ms por passo para 15 mil partículas em C++ (CPU)**. Código de exemplo no GitLab do Inria | **É o desenho mais próximo do que queremos para a camada A.** Limitações declaradas pelos autores: o vórtice não satisfaz Navier–Stokes e não há acoplamento de duas vias com sólidos — exatamente o que a camada B cobre |
| Fedkiw, Stam, Jensen, "Visual Simulation of Smoke" (SIGGRAPH 2001) | Confinamento de vorticidade | Já em uso |
| Selle, Rasmussen, Fedkiw, "A Vortex Particle Method for Smoke, Water and Explosions" (SIGGRAPH 2005) | Partículas de vórtice que injetam rotação na grade | Subvórtices de sucção como partículas de vórtice |
| Kim, Thürey, James, Gross, "Wavelet Turbulence for Fluid Simulation" (SIGGRAPH 2008) | Detalhe sintético sobre grade grossa | Conceito por trás da camada C |
| Crane, Llamas, Tariq, GPU Gems 3 cap. 30 (2007) | Fluido 3D em GPU com obstáculos voxelizados e raymarch | Receita de contornos e voxelização |

### 7.3 Cinema

- **Twisters (2024), ILM.** Os tornados foram **animados primeiro com um rig** (para definir "atuação", continuidade e limites físicos) e só depois simulados. A simulação usou o **ILM Pyro**, que começou como uma camada sobre o Pyro do Houdini e evoluiu para solvers próprios. Para obter detalhe, a cunha do tornado foi dividida em **blocos volumétricos 3D** simulados separadamente, com troca de velocidade nas fronteiras; ainda assim alguns não cabiam na memória. Controles de arte: forças, emissão, dissipação, pressão, empuxo e temperatura. Lição para nós: **animação dirige, simulação detalha** — o mesmo princípio do híbrido.
- **Into the Storm (2014), Method Studios (sequência final).** O tornado foi decomposto em **camadas**: núcleo, centro tipo nuvem, casca externa, camada de contato com o solo e tentáculos. Layout e velocidade de rotação no Maya; volumes e ruído no Houdini (DOPs). Outros estúdios no filme usaram ThinkingParticles e FumeFX para destruição. Lição: **o funil não é um volume só** — são camadas com densidade, ruído e velocidade próprias, compostas.

## 8. Renderização do funil

### 8.1 O que é o funil visível

O funil de condensação **não é o vento**: é a região onde a pressão caiu o bastante para o vapor condensar. Ar que entra no vórtice expande e esfria adiabaticamente; onde a pressão local fica abaixo da pressão do nível de condensação por levantamento (LCL), aparece nuvem. Portanto:

```
z_LCL  ≈ 125 m · (T − T_orvalho)                      # regra de Espy; ar úmido: 300–800 m
p_cond = p_solo − ρ g z_LCL                           # pressão na base da nuvem
funil  = { x : p_hidrostática(z) − Δp_vórtice(x) ≤ p_cond }
       ⇔  Δp_vórtice(x) ≥ ρ g (z_LCL − z)
```

Consequências diretas, úteis para arte e gameplay:

- O funil **é mais largo em cima e afina para baixo** naturalmente (em cima falta pouco déficit de pressão para condensar).
- Ele **toca o chão** quando `Δp_eixo(z=0) ≥ ρ g z_LCL`. Com Rankine, `Δp = ρ V_max²`, logo `V_max ≥ sqrt(g · z_LCL)`: para LCL de 500 m, ~70 m/s. Tornado mais fraco ou ar mais seco = funil que não chega ao chão, **embora o vento e os detritos estejam lá**.
- Dois botões de arte fisicamente motivados: **umidade** (`z_LCL`) e **intensidade** (`V_max`).

Implementação: com a camada A, `Δp(r, z)` tem forma fechada (seção 2.1) — dá para avaliar direto no raymarch. Com a camada B, use a pressão do solver (`p_solver · ρ / Δt`, se o solver guarda a pressão escalada por `Δt`) somada à analítica. Densidade de condensado:

```glsl
float excesso = dp_vortice(x) - RHO * G * (z_lcl - x.y);      // Pa
float nuvem   = smoothstep(0.0, LARGURA_TRANSICAO, excesso);  // 0..1
nuvem *= 0.6 + 0.4 * ruido_fbm(x_distorcido_por_curl);        // erosão das bordas
```

### 8.2 Nuvem de detritos e poeira na base

Campo escalar `poeira` advectado na grade (camada B), com fonte no chão:

```
fonte(x, z no solo) = k_solo(material) · max(0, |u_rente_ao_chão| − u_limiar)^n     # n ~ 2–3; u_limiar ~ 15–25 m/s
queda:    poeira é advectada com (u − w_s · ŷ), w_s = velocidade terminal (0,5–3 m/s)
dissipa:  poeira *= exp(−dt / τ)
cor:      vem do material do solo sob o tornado (terra vermelha, asfalto, lavoura) + cor média dos prédios destruídos
```

É a poeira, não o condensado, que escurece a base e dá a "saia" do tornado. Sobre ela, as partículas de detrito (documento 06).

### 8.3 Raymarch com espalhamento

Reaproveitar o `CompositorEffect` do projeto irmão, com estes pontos:

- **Dois meios:** condensado (albedo ~0,99, branco/cinza) e poeira (albedo 0,5–0,8, colorida). Somar coeficientes de extinção; a cor do espalhamento é a média ponderada.
- **Beer–Lambert** por passo: `T *= exp(−σ_t · ds)`; integração com conservação de energia (`S · (1 − exp(−σ_t ds)) / σ_t`).
- **Fase:** Henyey–Greenstein de dois lóbulos (`g₁ ≈ 0,8`, `g₂ ≈ −0,3`, mistura 0,5–0,7) para ter franja prateada contra o sol e lado escuro crível.
- **Luz do sol:** em vez de marchar em direção à luz em cada amostra, pré-compute um **volume de sombra** de baixa resolução (ex.: 64×32×64, um compute por quadro que acumula a profundidade óptica na direção do sol). Uma leitura de textura por amostra.
- **Espalhamento múltiplo barato:** oitavas à la Wrenninge (somar 2–3 termos com extinção e anisotropia reduzidas) ou o termo "powder" do Nubis (Schneider, Guerrilla). Sem isso, o funil fica preto demais no miolo.
- **Passos:** 48–64 amostras, **jitter com ruído azul** + acumulação temporal; tamanho do passo crescente com a distância; pular espaço vazio com um *mip* de ocupação.
- **Resolução:** meia resolução (ou um quarto) com *upsample* guiado por profundidade; reprojeção temporal usando o vetor de movimento do próprio vento para não borrar a rotação.
- **Céu:** a base da nuvem-mãe (wall cloud) pode ser um disco de densidade em `z ≥ z_LCL` com o mesmo shader; o funil "pendura" dela sem costura porque a fórmula 8.1 já produz densidade cheia em `z = z_LCL`.

## 9. Ordem de implementação sugerida

1. Camada A em GLSL **e** em GDScript (mesma função, teste de paridade): Vatistas + camada limite + translação. Visualizar com partículas.
2. Funil por isosuperfície de pressão no raymarch existente (8.1), só com a camada A.
3. Ligar a camada B com forçamento (4.2) e domínio móvel (4.3); voxelização por OBB (4.4).
4. Poeira como escalar na grade (8.2) e curl-noise nas partículas (5).
5. Eixo curvo como filamento (2.6/3.3) e subvórtices.
6. Só então otimizar: red-black SOR ou multigrid, volume de sombra, meia resolução.

## Fontes

**Solvers e turbulência**
- Stam, "Stable Fluids" (SIGGRAPH 1999): https://www.dgp.toronto.edu/public_user/stam/reality/Research/pdf/ns.pdf
- Fedkiw, Stam, Jensen, "Visual Simulation of Smoke" (2001): https://doi.org/10.1145/383259.383260
- Selle, Fedkiw, Kim, Liu, Rossignac, "An Unconditionally Stable MacCormack Method" (2008): https://doi.org/10.1007/s10915-007-9166-4
- Selle, Rasmussen, Fedkiw, "A Vortex Particle Method for Smoke, Water and Explosions" (2005): https://doi.org/10.1145/1073204.1073282
- Zhang, Bridson, Greif, "Restoring the Missing Vorticity in Advection-Projection Fluid Solvers" (IVOCK, 2015): https://doi.org/10.1145/2766982
- McAdams, Sifakis, Teran, "A Parallel Multigrid Poisson Solver for Fluids Simulation on Large Grids" (SCA 2010): https://doi.org/10.2312/SCA/SCA10/065-073
- Bridson, Hourihan, Nordenstam, "Curl-Noise for Procedural Fluid Flow" (2007): https://www.cs.ubc.ca/~rbridson/docs/bridson-siggraph2007-curlnoise.pdf
- Kim, Thürey, James, Gross, "Wavelet Turbulence for Fluid Simulation" (2008): https://www.cs.cornell.edu/~tedkim/WTURB/ e https://doi.org/10.1145/1360612.1360649
- Bridson e Müller-Fischer, notas do curso "Fluid Simulation" (SIGGRAPH 2007): https://www.cs.ubc.ca/~rbridson/fluidsimulation/fluids_notes.pdf
- Crane, Llamas, Tariq, "Real-Time Simulation and Rendering of 3D Fluids", GPU Gems 3 cap. 30: https://developer.nvidia.com/gpugems/gpugems3/part-v-physics-simulation/chapter-30-real-time-simulation-and-rendering-3d-fluids
- Batty, Bertails, Bridson, "A Fast Variational Framework for Accurate Solid-Fluid Coupling" (2007): https://www.cs.ubc.ca/labs/imager/tr/2007/Batty_VariationalFluids/
- Angelidis e Neyret, "Simulation of Smoke based on Vortex Filament Primitives" (SCA 2005): https://doi.org/10.1145/1073368.1073380
- Weißmann e Pinkall, "Filament-based smoke with vortex shedding and variational reconnection" (2010): https://doi.org/10.1145/1778765.1778852

**Lattice Boltzmann**
- FluidX3D (README, tabela de memória e desempenho): https://github.com/ProjectPhysX/FluidX3D
- FluidX3D, licença: https://github.com/ProjectPhysX/FluidX3D/blob/master/LICENSE.md
- Lehmann, "Esoteric Pull and Esoteric Push" (2022): https://doi.org/10.3390/computation10060092
- Lehmann et al., precisão FP16 em LBM: https://arxiv.org/abs/2112.08926
- LBM de vento em Godot 4 (MIT): https://github.com/Marko534/godot-fluidsim-lbm

**Tornado: ciência**
- Orf, simulação de 10 m com um quarto de trilhão de pontos (AMS 2020): https://ams.confex.com/ams/2020Annual/webprogram/Paper367581.html
- Blog da AMS sobre a mesma simulação: https://blog.ametsoc.org/2020/01/14/10-m-resolution-quarter-trillion-gridpoint-tornadic-supercell-simulation-mesmerizes/
- Relatório Blue Waters 2019 (Orf): https://bluewaters-archive.ncsa.illinois.edu/liferay-content/document-library/BW-Annual-Report-2019/orf_thunderstorms.pdf
- Vídeos e material de Leigh Orf: https://orf.media/
- CM1 (George Bryan, NCAR): https://www2.mmm.ucar.edu/people/bryan/cm1/
- Rotunno, "The Fluid Dynamics of Tornadoes" (swirl ratio, regimes): https://www2.mmm.ucar.edu/people/rotunno/Papers/FluidDynamicsTornadoes2.pdf
- Razão de swirl e toque no solo em diferentes câmaras: https://par.nsf.gov//servlets/purl/10335547
- Influência da razão de swirl na estrutura de vórtices tipo tornado: https://par.nsf.gov/biblio/10610999-influence-swirl-ratio-structure-dynamics-tornado-like-vortices

**Tornado: computação gráfica**
- Ding e Wan, "Physically-Based Simulation of Tornadoes" (VRIPHYS 2005): https://cs.uwaterloo.ca/~jwlwan/papers/WanDing05.pdf e https://cs.uwaterloo.ca/~jwlwan/projects/tornado.html
- Ding, dissertação (Univ. de Waterloo): https://uwspace.uwaterloo.ca/handle/10012/1200
- Liu, Wang, Gong, Peng, "Real time simulation of a tornado" (2007): https://link.springer.com/article/10.1007/s00371-007-0118-7 (resumo também em https://hgpu.org/?p=1996)
- Amador Herrera et al., "Cyclogenesis" (2024): https://doi.org/10.1145/3658149 ; PDF: https://storage.googleapis.com/pirk.io/papers/Amador-Herrera.etal-2024-Cyclogenesis.pdf ; código: https://github.com/AgrosAmad/CycloCore
- Chen, Gain, Chomaz, Cani, "TwisterForge" (MIG 2024): https://doi.org/10.1145/3677388.3696335 ; PDF: https://jiongchen.github.io/files/tornado-paper.pdf ; slides: https://jiongchen.github.io/files/tornado-slides.pdf ; código: https://gitlab.inria.fr/geomerix/public/twisterforge

**Cinema**
- SIGGRAPH Blog, "The Special and Visual Effects Behind 'Twisters'": https://blog.siggraph.org/2024/12/the-special-and-visual-effects-behind-twisters.html/
- befores & afters, "'Twisters': what went into a storm": https://beforesandafters.com/2025/05/16/twisters-what-went-into-a-storm
- ILM, página de Twisters: https://www.ilm.com/vfx/twisters/
- fxguide, "Into the Storm: a trio of tornadoes": https://www.fxguide.com/?p=52513

**Renderização volumétrica**
- Schneider (Guerrilla), "The Real-time Volumetric Cloudscapes of Horizon Zero Dawn": https://www.guerrilla-games.com/read/the-real-time-volumetric-cloudscapes-of-horizon-zero-dawn
- Godot, `CompositorEffect`: https://docs.godotengine.org/en/stable/classes/class_compositoreffect.html
- Godot, `Texture3DRD`: https://docs.godotengine.org/en/stable/classes/class_texture3drd.html

## Não confirmado neste documento

- As fórmulas dos vórtices de Burgers–Rott, Sullivan e Vatistas, a regra de Espy e os coeficientes numéricos (1,585; 0,715; 37,905) vêm da literatura clássica de dinâmica dos fluidos e **não foram conferidas contra uma fonte aberta nesta pesquisa**. Validar numericamente (teste de paridade GLSL × GDScript e gráfico de `v_θ(r)`) antes de calibrar o jogo.
- Limiares exatos de swirl ratio: variam por câmara; os valores da tabela são faixas aproximadas.
- Todo o orçamento de milissegundos da seção 6 é estimativa; não há medição em RTX 4060 Laptop.
- O artigo de Liu et al. 2008 (Graphical Models) foi identificado por citação; não achei URL aberta que respondesse.
- A licença do repositório do TwisterForge no GitLab do Inria não foi verificada.
- Desempenho do FluidX3D especificamente na RTX 4060 **Laptop** não foi verificado (a tabela do README lista muitas GPUs; conferir lá).
