# A física do Project Vortex

O que o simulador calcula, de onde vem cada fórmula e o que os testes medem.
O levantamento bruto, com todas as fontes e o que **não** foi confirmado, está em [pesquisa/](pesquisa/).

Unidades SI em todo o projeto. Ar: $\rho = 1{,}2$ kg/m³, $g = 9{,}81$ m/s².

## Resumo

| Parte | O que é | Onde |
|---|---|---|
| Campo alvo | Modelo analítico de vórtice: Vatistas n=2, influxo e subida que fecham a continuidade, camada limite, subvórtices, translação | `wind_common.glslinc`, `tornado_model.gd` |
| Solver | Euleriano em grade colocada, 60 passos/s, relaxado para o campo alvo | `shaders/compute/wind_*.comp` |
| Funil visível | Condensação onde a queda de pressão iguala a pressão hidrostática até a base da nuvem | `dens_sources.comp`, `volume_march.comp` |
| Dano | Carga de vento no estilo de norma, resistência calibrada pela escala EF, falha progressiva em grafo | `aero.gd`, `structure.gd` |
| Detritos | Corpos rígidos com força normal por face, autorrotação, Magnus, decolagem; partículas com arrasto | `debris_manager.gd`, `debris.gdshader` |
| Destruição fina | Peça solta quebra ao bater, árvore parte no tronco, detrito danifica o que está preso, vidro estilhaça | `fracture.gd`, `debris_manager.gd`, `structure.gd` |

O simulador é um **híbrido**: o vórtice vem de um modelo analítico e o solver da GPU acrescenta o que
o modelo não tem (obstáculos, esteiras, turbulência, advecção das nuvens). Um solver puro, em 256 m de
caixa, não forma um tornado sozinho: o tornado real é alimentado por uma tempestade de 10 km de altura.

## 1. Campo alvo: o modelo do vórtice

Coordenadas cilíndricas em volta do eixo: $r$ distância, $z$ altura, $\rho = r / R(z)$, onde
$R(z) = R_0 (1 + a z)$ é o raio do vento máximo (o núcleo alarga com a altura).

### 1.1 Vento tangencial (Vatistas, n = 2)

$$v_t(\rho) = V_{max} \, \frac{\sqrt{2}\,\rho}{\sqrt{1 + \rho^4}}$$

Rotação de corpo rígido no núcleo ($v_t \propto r$), vórtice potencial fora ($v_t \propto 1/r$), pico
suave em $\rho = 1$. É a família de Vatistas, Kozel & Mih (1991) com $n = 2$, que fica muito perto do
vórtice de Burgers-Rott e tem a vantagem de dar a pressão em forma fechada.

### 1.2 Pressão: equilíbrio ciclostrófico

Num vórtice a força centrífuga é equilibrada pelo gradiente de pressão, $dp/dr = \rho_{ar} v_t^2 / r$.
Integrando o perfil acima de $r$ até o infinito:

$$\Delta p(\rho) = \rho_{ar} V^2 \left[ \frac{\pi}{2} - \arctan(\rho^2) \right] \qquad \Delta p(0) = \frac{\pi}{2}\rho_{ar}V^2 = 1{,}571\,\rho_{ar}V^2$$

Para comparar: Rankine dá $1{,}0\,\rho V^2$, Burgers-Rott $1{,}70$, Vatistas n=1 $2{,}0$.
$V$ aqui é o vento **acima** da camada limite ($0{,}884\,V_{max}$, ver 1.4): a pressão é imposta de cima e
não varia através da camada limite.

**Teste** (`_test_cyclostrophic`): a integral numérica de $v_t^2/r$ bate com a forma fechada em
$\rho = 0;\ 0{,}5;\ 1;\ 2$ (erro < 2·10⁻⁴). Com $V_{max} = 95$ m/s o modelo dá 133 hPa de déficit; o
tornado de Manchester, SD (2003) mediu 100 hPa com 92 a 98 m/s. O modelo erra para mais em ~30%.

### 1.3 Influxo radial e corrente ascendente

Com $\zeta = z / z_m$ ($z_m$ = profundidade da camada de influxo) e $F(\zeta) = \zeta^2 / (1 + \zeta^2)$:

$$u_r = -U_r \, \frac{2\rho}{1+\rho^2} \, \frac{F'(\zeta)}{0{,}6495} \qquad w = 6{,}158 \, \frac{z_m}{R} \, U_r \, \frac{F(\zeta)}{(1+\rho^2)^2}$$

O par satisfaz a continuidade, $\frac{1}{r}\frac{\partial (r u_r)}{\partial r} + \frac{\partial w}{\partial z} = 0$.
É a estrutura do modelo de Baker & Sterling (2017), com uma troca: lá a função de altura é
$\ln(1+\zeta^2)$, que cresce sem limite; aqui $F$ satura em 1, para a subida não disparar numa caixa de
128 m de altura. $U_r$ é o influxo máximo (em $\rho = 1$, $\zeta = 0{,}577$) e a **razão de giro** do
modelo é $S = V_{max} / U_r$ (padrão 2,0). Não confundir com a razão de giro de câmara de Ward,
$S = r_0 \Gamma / (2 Q h)$, em que ocorre a transição para duas células (~0,5) e para subvórtices (~1).

O modo de **duas células** multiplica $w$ por $1 - 2\,c\,e^{-4\rho^2}$: com $c > 0{,}5$ o ar desce pelo
eixo e sobe num anel, como nos tornados largos.

**Teste** (`_test_continuity`): divergência numérica do par < 10⁻³·$U_r/R$ em 25 pontos.

### 1.4 Camada limite

$$g(z) = \frac{(1 - e^{-s})(1 + 0{,}4\,e^{-s/4})}{1{,}1316} \qquad s = z/\delta,\ \delta = 1{,}2\ \text{m}$$

O vento cai a zero no chão, tem o **máximo a ~4 m de altura** e acima disso vale 0,884 do pico. É uma
forma empírica escolhida para reproduzir duas observações: o máximo muito perto do chão (radares móveis:
5 a 15 m; Kosiba & Wurman) e o chão mais forte que o alto (o "canto" do tornado; Fiedler & Rotunno dão
até 5/3, radar dá ~30% a 15 m). Aqui o ganho é de 13%: conservador.

### 1.5 Subvórtices, translação e vento ambiente

- **Subvórtices de sucção** (EF4: 3, EF5: 4): vórtices de Vatistas com raio $0{,}22R$ e força
  $0{,}2\,V_{max}$, girando a $0{,}85R$ do eixo com metade da velocidade tangencial.
- **Translação**: o ar perto do eixo anda com a tempestade ($\vec{U}_t \, e^{-\rho^2/36}$). É o que
  deixa o lado direito da trajetória mais forte que o esquerdo.
- **Vento ambiente**: perfil logarítmico, $U(z) = U_{10} \ln(z/z_0) / \ln(10/z_0)$, $z_0 = 0{,}1$ m.
  No **modo furacão** esse é o campo alvo inteiro (vento reto com rajadas).

### 1.6 Presets pela Escala Fujita Melhorada

A escala EF mede a rajada de 3 s **em relação ao chão**, que soma giro, influxo, translação e
subvórtices. Por isso o preset guarda o pico desejado (meio da faixa da classe) e `apply_ef()` acha
por bisseção o $V_{max}$ do vórtice que o produz.

| Classe | Faixa (m/s) | Pico do preset | $V_{max}$ do vórtice | Influxo $U_r$ | Raio $R_0$ | Translação | Déficit central | Funil no chão |
|---|---|---|---|---|---|---|---|---|
| EF0 | 29–38 | 33,5 | 20,8 | 10,4 | 10 m | 8 m/s | 6 hPa | não toca |
| EF1 | 38–49 | 43,5 | 29,0 | 14,5 | 15 m | 9 m/s | 12 hPa | não toca |
| EF2 | 50–60 | 54,5 | 38,1 | 19,0 | 20 m | 10 m/s | 21 hPa | não toca (21 m de raio a 100 m) |
| EF3 | 61–74 | 66,5 | 48,1 | 24,0 | 26 m | 11 m/s | 34 hPa | 16 m de raio |
| EF4 | 74–89 | 80,5 | 49,2 | 24,6 | 33 m | 12 m/s | 36 hPa | 22 m |
| EF5 | > 89 | 97,0 | 59,6 | 29,8 | 42 m | 13 m/s | 53 hPa | 42 m |

Raio e translação por classe são **estimativa**: não existe tabela publicada (tornados reais de mesma
classe variam de 20 m a mais de 1 km de largura). Tabela gerada por `tools/print_presets.gd`.

**Teste** (`_test_ef_presets`): varredura fina do anel do vento máximo; o pico de cada preset cai na sua classe.

## 2. O solver na GPU

Grade colocada (tudo no centro da célula), células cúbicas, caixa de 256×128×256 m. Um passo de 1/60 s:

| Passe | O que faz |
|---|---|
| `wind_advect` | Advecção semi-Lagrangiana com retrocesso RK2 (Stam 1999) |
| `wind_forces` | Relaxamento para o alvo, rajadas, turbulência, arrasto do chão e dos obstáculos |
| `wind_curl` + `wind_confine` | Confinamento de vorticidade (Fedkiw, Stam & Jensen 2001) |
| `wind_divergence` | Divergência e máscara de sólido (obstáculos vêm de um mapa de alturas) |
| `wind_sor` × 16 | Equação de Poisson da pressão: 8 varreduras de SOR vermelho-preto (fase 5; antes, 20 a 30 iterações de Jacobi) |
| `wind_project` | Subtrai o gradiente de pressão |
| `dens_advect` + `dens_sources` | Condensado, poeira e pó de destroço |
| `light_shadow`, `wind_probe` | Sombra do sol no volume; cópia reduzida para a CPU |

**Relaxamento** ("nudging", a técnica de assimilação de dados da meteorologia):

$$\frac{d\vec{v}}{dt} = \frac{\vec{v}_{alvo} - \vec{v}}{\tau} \qquad \frac{1}{\tau} = k\left(0{,}25 + 0{,}75\,e^{-\rho^2/16}\right)$$

Perto do eixo $\tau \approx 0{,}5$ s e o vórtice é imposto; a mais de ~6 núcleos $\tau \approx 2$ s e o
solver tem tempo de criar esteiras atrás das casas e redemoinhos próprios.

**Pressão** (fase 5). A equação de Poisson $\nabla^2 p = \nabla\cdot\vec v$ é resolvida por Gauss-Seidel
vermelho-preto com sobre-relaxação (SOR), gravando no lugar:

$$p_i \leftarrow p_i + \omega\left(\frac{\sum_{viz} p_j - h^2\,(\nabla\cdot\vec v)_i}{6 - n_{parede}} - p_i\right) \qquad \omega = 1{,}6$$

As células de uma cor só leem as da outra, então cada meia varredura é um despacho sem corrida entre
threads, sobre metade da grade. Faces abertas da caixa: $p = 0$; chão e obstáculos: parede (o vizinho
sai da soma). O chute inicial é a pressão do passo anterior × 0,96. Oito varreduras convergem mais que as
30 iterações de Jacobi de antes e custam um quarto (medidas em [DESEMPENHO.md](DESEMPENHO.md)).

Com poucas varreduras o laço "pressão de um passo vira o chute do seguinte" tem um limite de
estabilidade, achado por medição: explode quando $(\omega - 1)^{n}$ passa de ~0,35 (2 varreduras com
$\omega = 1{,}7$, ou 6 com 1,85) e é estável abaixo disso. Com $\omega = 1{,}6$ e 8 varreduras o fator é
0,017.

**Autoteste** (`--selftest`, tornado EF3 parado, medido em 01/12/2026 na RTX 4060 Laptop; entre
parênteses, o Jacobi de antes):

| Verificação | `medium` | `high` | Critério |
|---|---|---|---|
| Vento tangencial a 40 m, em 0,5 / 1 / 1,5 / 2 / 3 R: erro médio | 5,5% (6,4%) | 5,8% (6,9%) | < 15% |
| Corrente ascendente a 0,8 R e 60 m (modelo: 10,3 m/s) | 6,8 m/s (7,1) | 7,3 m/s (7,6) | positiva |
| Influxo radial a 1,5 R e 6 m | −7,5 m/s (−7,0) | −10,4 m/s (−9,6) | negativo |
| Divergência RMS depois da projeção | 0,039 1/s (0,041) | 0,044 1/s (0,047) | < 5% de $V_{max}/R$ (deu 2,1% e 2,4%) |
| Vento máximo na grade | 58,0 m/s (57,4) | 57,5 m/s (56,7) | 0,7 a 1,6 × $V_{max}$ |

O maior erro do perfil é em 0,5 R: a sonda de 4 m e a difusão numérica arredondam o núcleo.

**Limitação conhecida**: a projeção em grade colocada tira só ~31% da divergência a cada passo (sobram
68 a 69%, tanto com o SOR quanto com o Jacobi, e também com 40 varreduras: o limite é do estêncil, não
do número de iterações). O que sobra é pequeno (2% da taxa de deformação do vórtice) porque o campo
alvo já é quase sem divergência, mas uma grade escalonada (MAC) faria melhor. Está no roadmap.

## 3. O funil visível

O funil de um tornado não é fumaça: é **nuvem**. O ar úmido que entra no núcleo se expande com a queda
de pressão, esfria e condensa. Em equilíbrio hidrostático, a superfície do funil é a isóbara da pressão
da base da nuvem:

$$\Delta p(r, z) \ \ge\ \rho_{ar}\, g\, (z_{base} - z)$$

Consequências que o simulador reproduz sem nenhum ajuste artístico:

- o funil **alarga com a altura** e some dentro da base da nuvem;
- tornado fraco **não tem funil até o chão**: só a nuvem de detritos gira lá embaixo. O funil toca o
  chão quando $V_{max} \gtrsim \sqrt{g\,z_{base}/1{,}571}\,/\,0{,}884$ (41,9 m/s com a base a 220 m);
- baixar a base da nuvem (ar mais úmido) engorda o funil.

A condição está escrita uma vez só em GLSL (`cs_funnel()` em `inc/cloud_shape.glslinc`, na forma
$z \ge z_{base} - \Delta p / (\rho g)$) e é usada pelo solver e pelo raymarch. Dentro da caixa o
condensado relaxa para esse equilíbrio (3 1/s para formar, 0,7 1/s para evaporar) e é carregado pelo
vento. O raymarch desenha a superfície analítica no volume inteiro e usa o condensado do solver como
perturbação da borda (seção 3.1). **Teste**: `_test_funnel`.

### 3.1 O que é físico e o que é arte no volume (reforma de dez/2026)

A imagem das nuvens foi refeita contra referências (`docs/pesquisa/07-referencias-visuais.md`). O
critério foi manter a física onde ela existe e dizer com todas as letras onde não existe.

**Físico** (tem fórmula e teste):

- a superfície do funil, pela condição acima, com os subvórtices; por isso o EF0 e o EF1 têm só um
  cone curto pendurado na nuvem e o funil só toca o chão a partir de ~42 m/s;
- a velocidade com que o detalhe gira em volta do eixo: a velocidade angular do próprio modelo
  (Vatistas), $\Omega(\rho) = 1{,}25\,V_{max} / (R\sqrt{1+\rho^4})$: corpo rígido no núcleo e $1/r^2$ fora,
  o que estica as feições em espiral;
- a poeira e o pó de destroço (campo do solver), e a perturbação que o solver faz na borda do funil.

**Aproximação de transporte de luz** (fórmulas de render, não medidas; guia §7.4): extinção de
0,17 1/m no condensado (livre caminho médio de ~6 m, nuvem densa), albedo 0,86, sombra até o sol em 4
amostras, oitavas de espalhamento múltiplo (Wrenninge 2013), fase de Henyey-Greenstein dupla
(g = 0,4 e −0,3), borda "powder" e oclusão do ambiente pela profundidade dentro da nuvem.

**Arte** (parâmetros de aparência, sem fonte física; quase todos no painel `G`):

| O quê | Onde | Valor | De onde veio |
|---|---|---|---|
| Nuvem-parede: rebaixamento | `look.wall_drop` | 38% da altura da base (84 m), menor em tornado fraco | guia §1.2: 1/4 a 1/2, estimado em fotos |
| Nuvem-parede: raio | `look.wall_radius` | 4·R0 + 60 m (100 a 250 m) | "pelo menos 3× o funil" |
| Cauda, degrau do mesociclone, lóbulos | `cs_wall()` | 0,55 e 0,2 do rebaixamento | fotos 4 e 6 do guia |
| Borda da tempestade e fenda clara | `cs_slot()`, `look.slot` | 1,9 raio da parede + 60 m do eixo, do lado do sol | guia §1.5 |
| Relevo da base | `cs_deck()` | bojos de até ~40 m para baixo | guia §1.1 (±30–80 m) |
| Erosão da borda | `u.ragged`, `cs_funnel_erosion()` | até ~1 escala de borda (6 a 22 m) no funil, 40 m na parede | guia §7.2 |
| Movimento do ruído | `cs_flow_noise()` | duas fases de 4 s; subida de 30% do giro | guia §7.3 e §4 (hipótese) |
| Núcleo oco | `u.hollow`, `cs_hollow()` | 95% vazio dentro de 50% do raio do funil | relatos de Keller (1928) e Hall |
| Curvatura do eixo | `look.bend` | até 12 m (19 m no EF1), só acima de 100 m | guia §2.3 |
| "Prato" | `CS_DISH_*` | superfície levantada 45 m onde a cabeça de pressão < 30 m | evita o disco liso junto à base |
| Névoa | `look.haze`, `haze_near` | 0,9 1/km, altura de escala 300 m; escura até 450 m | calibrada pelas razões do guia §3.7 |
| Cortina de chuva | `look.rain_curtain` | 1,3 1/km num semiespaço oposto ao sol | guia §1.6: "pode ser uma faixa de extinção" |
| Furacão: névoa e scud | `_pack_params`, `scud_hurricane()` | 2,2 a 7,5 1/km em bandas; scud a 1,4× o vento a 10 m | guia §6 (sem foto de chão) |

O "prato" merece nota: a condição física dá um funil que alarga sem limite ao chegar à base (o lado
direito da desigualdade vai a zero). É real, mas na cena virava um disco liso de borda dura. Onde a
cabeça de pressão é menor que 30 m (acima de $z_{base} - 30$ m, longe do eixo) a superfície é levantada
para dentro da camada de nuvem; abaixo disso ela é exatamente a de `TornadoModel.funnel_radius()`.

**Razões de luminância medidas** nos PNG (EF3, `high`, mesma cena dos dois lados; sRGB → linear),
contra as metas do guia §3.7:

| Razão | Meta | Medido |
|---|---|---|
| faixa do horizonte : base | 15 (8 a 25) | 14,7 |
| funil de frente : base | 6 a 9 | 7,9 |
| funil de frente : funil em contraluz | 10 a 30 (mínimo 5) | 8,7 (abaixo da meta de 10, acima do mínimo) |
| funil em contraluz : faixa do horizonte | ≤ 0,1 | 0,06 |
| funil em contraluz ≤ base | sim | sim (0,044 contra 0,049) |
| funil de frente : faixa do horizonte | 0,4 a 0,6 | 0,54 |
| cortina de chuva : faixa do horizonte | 0,3 a 0,5 | 0,48 |
| flanco da nuvem-parede voltado para a fenda : base | 2 a 3 | 2,0 |
| lado claro : lado de sombra do funil, luz lateral | 1,5 a 3 | 6,0 (fora: o lado de sombra fica escuro demais) |

**Poeira**: levantada do chão onde o vento passa de 16 m/s, com fluxo $\propto u^2 (u - u_t)$
(saltação, Bagnold), e caindo a 1,5 m/s.

## 4. Cargas de vento e dano

### 4.1 Peça presa

Pressão dinâmica vezes área vezes coeficiente, como numa norma de vento (ASCE 7):

$$F = q\,A\,(C_{ext} + C_{int}) + k_{vent}\,\Delta p\,A - m\,g\,n_y \qquad q = \tfrac{1}{2}\rho_{ar}U^2$$

| Coeficiente | Valor | Origem |
|---|---|---|
| Telhado, sucção média | 1,0 | ASCE 7-10: campo −0,9, bordas até −1,7 |
| Parede de frente + sucção de trás | 0,8·\|n·û\| + 0,5 | ASCE 7 (barlavento +0,8, sotavento −0,5) |
| Pressão interna, casa fechada | 0,18 | ASCE 7 |
| Pressão interna, casa aberta | 0,55 | ASCE 7 (parcialmente fechada) |
| $k_{vent}$: fração do déficit do núcleo | 0,2 | **estimativa** (a casa vaza; ver pesquisa/03) |

$U$ é o vento livre em volta da estrutura (o maior entre 4 pontos a 6 m das paredes, na altura do
beiral), não o vento dentro da esteira da própria casa.

### 4.2 Resistência: calibrada pela escala EF

Cada peça tem um vento de falha $v_{fail}$ tirado dos Graus de Dano do indicador FR12 (casa de 1 a 2
famílias) do relatório da Texas Tech (2006). A resistência é a carga nesse vento, de frente, com a casa
fechada. Cada peça sorteia ±10% e cada casa tem uma "qualidade de construção" de ±10%.

| Peça | $v_{fail}$ (m/s) | Grau de dano da escala EF (esperado; mín–máx) |
|---|---|---|
| Telhas (partículas) | a partir de 28 | DOD 2: perda de cobertura (35; 28–43) |
| Chaminé | 44 | DOD 4: deck do telhado levanta, chaminé cai (43; 36–52) |
| Painel do telhado | 53 | DOD 6: grandes seções do telhado removidas (54,5; 46,5–63,5) |
| Empena | 56 | entre DOD 6 e DOD 7 |
| Painel de parede | 60 | DOD 7: paredes externas caem (59; 50–68) |
| Parede interna | 68 | DOD 8: só os cômodos internos de pé (68) |
| Fundação | nunca | DOD 10: laje varrida (89): é o que sobra |
| Galpão, trailer | 40 | casa móvel: desliza 39, tomba 44, destruída 57 |
| Árvore | 43 | desenraiza 39–42, tronco parte 46–49 |
| Poste | 53 | poste de madeira quebra (53; 44–63) |
| Cerca | 34 | **estimativa** (30 a 38): a escala EF não tem indicador de cerca |

### 4.3 Falha progressiva

A casa é um **grafo de suporte** (a ideia do NVIDIA Blast): peças ligadas às vizinhas e ao chão, cada
ligação com um peso.

$$\text{resistência atual} = \text{resistência} \times \frac{\sum \text{pesos das ligações que restam}}{\sum \text{pesos iniciais}}$$

Quando uma peça se solta, as vizinhas perdem a ligação com ela e ficam mais fracas; sem o telhado as
paredes perdem mais 15% (o travamento do topo); uma abertura sobe a pressão interna de 0,18 para 0,55.
Peça que perde todo caminho até o chão cai junto. O resultado é o que se vê no campo: o telhado sai
primeiro, as paredes a barlavento depois, o cômodo interno por último.

**Teste** (`_test_structure`): 40 m/s nada se solta; 51,5 m/s só o telhado; a parede vizinha cai para
50% da resistência; 80 m/s tudo se vai, inclusive quem ficou sem apoio.

## 5. Detritos

### 5.1 Corpo rígido solto

Toda peça é uma caixa para a aerodinâmica. Em cada par de faces, com $v_n$ a componente do vento
relativo na normal da face:

$$\vec{F}_i = \tfrac{1}{2}\rho_{ar}\,C_n\,A_i\,|v_n|\,v_n\,\hat{n}_i \qquad C_n = 1{,}2$$

Num corpo compacto isso é arrasto; numa placa inclinada dá sustentação, porque a força é normal à placa.
Somam-se:

- **centro de pressão a barlavento** (0,22 do comprimento): o torque que faz a placa girar em vez de planar;
- **Magnus**: placa em autorrotação gera sustentação perpendicular ao vento, $C_{LA} \approx 0{,}42$ com
  razão de giro 0,64 (Tachikawa 1983; valores de memória, não reconferidos);
- **sustentação no chão**: $C_L = 0{,}4$ sobre a área em planta, que decide a decolagem;
- **rajadas abaixo da grade**: intensidade de turbulência 0,3, com ~1 s de período.

Números que saem daí e batem com o que é medido (`_test_aero`):

| Objeto | Resultado do modelo | Medido ou publicado |
|---|---|---|
| Compensado, 6,7 kg/m² | decola com 17 m/s | voa em EF0 |
| Painel de parede, 45 kg/m² | decola com 43 m/s | paredes arremessadas a partir de EF2 |
| Carro de 1500 kg | desliza com ~49 m/s | Fujita: 39 m/s (1090 kg); Schmidlin: tomba a 52 m/s |
| Carro de 1500 kg | decola com ~88 m/s | arremessado só em EF4–EF5 (Haan et al.) |

O **número de Tachikawa**, $K = \rho_{ar}U^2A / (2mg)$, é a razão entre força aerodinâmica e peso: perto
de 1 o objeto começa a se mover, e $U(K{=}1) = 4{,}04\sqrt{m/A}$.

**Árvore solta** (fase 5). A árvore desenraizada e a copa da que partiu não são uma placa: a copa é
porosa e se perfila com o vento. Ao se soltar, a peça troca os coeficientes pelos do HWIND
(`Aero.free_tree_cn`):

$$C_d\,A = 0{,}29 \times 0{,}4 \times \pi r_{copa}^2$$

com $C_d = 0{,}29$ sobre a área da copa e o fator de perfilamento 0,4 acima de 20 m/s (Peltola et al.
1999; o 0,4 é de memória, a pesquisa anota "até ~20%"). A sustentação de objeto no chão e o Magnus
ficam desligados (corpo poroso) e o giro é amortecido (os galhos cravam no chão: estimativa). Para a
árvore típica do vilarejo (10 m, copa de 3 m de raio, 2,3 t) o $C_d A$ cai de 19,2 para 3,3 m²:

| Vento | Arrasto / peso | Resultado |
|---|---|---|
| 66,5 m/s (pico de um EF3) | 38% (antes: 222%) | não vence o atrito de 0,7: fica onde caiu |
| 97 m/s (pico de um EF5) | 81% | é arrastada pelo chão, não levada pelo ar |

A queda terminal fica em 108 m/s (nenhuma corrente ascendente a sustenta). Medido no vilarejo, a copa da
árvore partida para a 20–40 m do toco; antes voava mais de 140 m.

### 5.2 Partículas

Terra, folhas, lascas e telhas seguem a equação do detrito compacto, linearizada no tempo de resposta:

$$\frac{d\vec{v}}{dt} = \frac{\vec{u}_{vento} - \vec{v}}{\tau} - g\,\hat{y} \qquad \tau = \frac{w_t}{g}$$

com velocidade terminal $w_t$ de 1,5 a 12 m/s. Amostram a mesma textura de velocidade que o solver grava.

## 6. Destruição fina

O que acontece com a peça **depois** que ela se solta, e três coisas que acontecem antes: o vidro, os
galhos e o impacto de detrito. As regras são funções puras em `scripts/world/fracture.gd`; quem as
aplica é o `DebrisManager`. **Testes**: `_test_fracture`, `_test_tree`, `_test_glass`, `_test_missile`.

### 6.1 Como o impacto é achado

Não há sinal de contato nem script por corpo. A cada atualização do rodízio (20 Hz; 10 Hz nos pedaços)
a velocidade da peça solta é comparada com a da atualização anterior. O que a força do vento e a
gravidade não explicam é o impulso dos contatos por unidade de massa:

$$\vec{j} = \vec{v}_1 - \vec{v}_0 - \left(\frac{\vec{F}_{vento}}{m} + \vec{g}\right)\Delta t \qquad \Delta v_{imp} = \min\left(|\vec{j}|,\ |\vec{v}_1 - \vec{v}_0|\right)$$

O mínimo com a mudança real de velocidade tira a peça **prensada** pelo vento contra uma parede (o
contato devolve a força inteira, $|\vec{j}|$ é grande, mas nada bateu). Nos primeiros 0,5 s depois de
se soltar a peça não conta: ela nasce encaixada nas vizinhas e o motor de física a expulsa com um
tranco que não é batida. Custo medido: nenhum além do rodízio que já existia. Ligar `contact_monitor`
em todas as peças soltas (sem nem tratar o sinal) deu a mesma física dentro do ruído das medições
(±0,5 ms no EF5); ficou a comparação de velocidades porque já entrega o $\Delta v$ e não cria sinal por corpo.

### 6.2 Peça solta que quebra ao bater

Uma viga guarda, na ruptura por flexão, a energia elástica $U = \mathrm{MOR}^2\,V / (18E)$ (biapoiada,
carga no meio). Igualando à energia cinética $\tfrac12\rho V v^2$ sai uma velocidade que **não depende
do tamanho da peça**:

$$v_c = \frac{\mathrm{MOR}}{3\sqrt{E\,\rho}} = 5{,}96\ \mathrm{m/s} \qquad\qquad v_{quebra} = \frac{v_c}{\sqrt{\eta}} = 8{,}4\ \mathrm{m/s}$$

com MOR = 40 MPa, $E$ = 10 GPa, $\rho$ = 500 kg/m³ e $\eta$ = 0,5 (a fração da energia do choque que
vira flexão da peça; o resto vai para o giro, para o outro corpo e para o amassamento local). São
8,4 m/s de variação brusca: cair deitada de 3,6 m. A peça quebra se $\Delta v_{imp} \ge v_{quebra}$.

| Peça | Vira | Regra do corte |
|---|---|---|
| Painel de parede, parede interna, cerca | 3 a 6 tábuas em pé | cortes verticais desiguais (±30%), ~0,7 m cada |
| Painel de telhado | 3 a 6 placas | cortes no lado maior |
| Empena | 3 a 6 tábuas em pé | cada uma com a altura do triângulo no seu meio |
| Galpão, trailer | 5 placas (4 paredes e a cobertura) | cada placa ainda quebra uma vez, em tábuas |
| Tábua, placa de painel | não quebra mais | último nível |

Os pedaços herdam posição, a velocidade do ponto do painel onde estavam ($\vec{v} + \vec\omega\times\vec{r}$,
mais um estalo de até 1,2 m/s para fora), cor, material e o padrão do shader (mesma semente, com o
deslocamento somado: a tábua continua a ripa do painel). **A massa se conserva**: cada pedaço leva a
fração da área que ocupa, e as frações somam 1. Voam com a mesma aerodinâmica das outras peças soltas.
Saem lascas (partículas na cor da peça e na da madeira crua) e uma baforada de pó junto ao chão.

Tetos: até 320 pedaços vivos (os mais antigos, parados há mais de 3 s, são reciclados), uma quebra por
tick de física (a que não coube fica para a próxima atualização da peça) e o teto de 900 peças soltas:
os pedaços só usam a folga que as peças inteiras deixam sob ele, menos uma reserva de 200 (no EF5, com
o vilarejo quase todo no chão, o teto de pedaços cai para 80).
Os pedaços não colidem com os outros detritos, só com o chão e com o que está preso: é uma
simplificação de custo (com as tábuas batendo umas nas outras a física do EF3 ia a 9 a 12 ms; assim fica em 6 a 8).

### 6.3 Árvore: tronco ou raiz

Critério do ForestGALES / HWIND: a árvore falha pelo menor dos dois momentos resistentes.

$$M_{quebra} = \frac{\pi}{32}\,f_{nó}\,\mathrm{MOR}\,d^3 \qquad\qquad M_{tomba} = C_{reg}\cdot SW \qquad\qquad SW = \rho_{verde}\,f_{forma}\,\frac{\pi}{4}d^2 h$$

Como $M_{quebra} \propto d^3$ e $M_{tomba} \propto d^2 h$, a razão vai com $d/h$: **árvore esguia parte,
árvore atarracada desenraiza**, e o solo ($C_{reg}$) desempata. Cada árvore sorteia a esbeltez (0,85 a
1,2 da espécie) e o $C_{reg}$ (110 a 180 N·m/kg). O vento de falha continua o calibrado pela escala EF
(seção 4.2): o critério só escolhe **como** ela falha.

| Espécie | $h/d$ | MOR verde | Resultado no vilarejo |
|---|---|---|---|
| Carvalho | 40 | 55 MPa | desenraiza sempre |
| Álamo | 60 | 35 MPa | parte em cerca de metade dos casos |
| Conífera | 52 | 38 MPa | parte só as mais esguias em solo firme |
| Arbusto | 25 | 50 MPa | desenraiza sempre |

No vilarejo padrão 7 das 46 árvores partem (15%). A escala EF põe o tronco partido ~7 m/s acima do
desenraizamento, com ±20% de faixa nos dois: algo como 1 árvore em 7 parte antes de tombar, o que bate.

A árvore que parte deixa o **toco** (corpo estático, de 12 a 20% da altura) e o corpo solto passa a ser
a copa com o resto do tronco; a massa do toco sai da massa do corpo. Antes disso, **galhos** saem como
partículas: folhas e raminhos a partir de 26,8 m/s, lascas de casca a partir de 33,1 m/s. A copa solta
usa a aerodinâmica de árvore da seção 5.1 e para a poucas dezenas de metros do toco.

O $d$ do critério é um diâmetro à altura do peito estimado pela esbeltez (12 a 25 cm), **não** o raio do
tronco desenhado, que é mais grosso (o desenho exagera o tronco para ele aparecer de longe).

### 6.4 Míssil de vento

Detrito que chega a pelo menos 15,2 m/s e perde 3 m/s ou mais num contato é um míssil. Ele procura,
por caixa, a peça presa que tocou (o impulso tem de apontar para longe dela: bater no chão ao lado de
uma cerca não conta). A energia entregue é a da variação brusca, nunca mais que a que ele trazia:

$$E = \tfrac12\,m\,\min(\Delta v_{imp},\,v_0)^2 \qquad\qquad \text{dano} = \frac{E}{E_{solta}} \qquad\qquad E_{solta} = 6{,}8\ \mathrm{kJ}\times\frac{\text{resistência da peça}}{24{,}2\ \mathrm{kN}}$$

A peça perde essa fração da resistência (o campo `health`, que multiplica a capacidade do grafo de
suporte) e se solta na hora se não sobrar nada, levando quem ela apoiava. A referência é o míssil do
ensaio de abrigo de tornado (tábua 2×4 de 6,8 kg a 44,7 m/s = 6,8 kJ), tomado como a energia que solta
o painel de parede nominal do vilarejo (2,7 × 2,8 m, 24,2 kN de resistência: um trabalho de
resistência × 0,28 m). **É estimativa**: o ensaio mede perfuração, não a queda do painel.

Exemplos: lixeira de 13 kg a 20 m/s tira 38% de um painel; tábua de furacão (4,1 kg a 15,2 m/s) tira
7%; um painel de telhado de 200 kg a 16 m/s derruba. Árvores e postes não são alvo (simplificação).
O vidro da peça atingida estilhaça com qualquer míssil.

### 6.5 Vidro

Cada peça com janela sorteia o vento em que o vidro estilhaça, 43 m/s ± 10% (FR12, grau de dano 3:
esperado 42,9; de 35,3 a 51,0). Quando o vento de referência da casa passa dele, ou quando um míssil
bate na peça, o vidro some (fica o vão escuro com cacos na moldura), saem cacos claros como partícula e
**a casa passa a contar como aberta**: a pressão interna sobe de 0,18 para 0,55 (seção 4.1).

Consequência: o telhado, calibrado para 53 m/s com a casa fechada, sai com
$53\sqrt{1{,}18/1{,}55} = 46$ m/s. É a cadeia causal real (a janela estoura, o telhado sai), e 46 m/s é
o limite de baixo do grau de dano 6 da escala EF (46,5). Mas a calibração da seção 4.2 já embutia casas
de verdade, que também perdem os vidros: o dano agregado subiu (tabela abaixo).

### 6.6 Limiares e efeito no dano

| Regra | Limiar | Origem |
|---|---|---|
| Peça solta quebra | $\Delta v_{imp} \ge 8{,}4$ m/s | $\mathrm{MOR}/(3\sqrt{E\rho})/\sqrt{\eta}$; MOR e $\rho$ da pesquisa/02 e 03; $E$ de memória; $\eta$ = 0,5 **estimativa** |
| Carência depois de soltar | 0,5 s | artefato do motor de física (ver 6.1) |
| Míssil: velocidade mínima | 15,2 m/s | menor míssil normalizado (envoltória, Código da Flórida; pesquisa/03) |
| Míssil: variação mínima | 3 m/s | **estimativa** (tira raspões) |
| Míssil: energia que solta o painel nominal | 6,8 kJ | ensaio de abrigo, FEMA P-361 / ICC 500 (perfuração); uso como queda do painel é **estimativa** |
| Vidro estilhaça | 43 m/s ± 10% | FR12 DOD 3 (42,9; 35,3–51,0) |
| Galhos pequenos / grandes | 26,8 / 33,1 m/s | escala EF, árvores, DOD 1 e 2 |
| Tronco × raiz | $M_{quebra} < M_{tomba}$ | ForestGALES (pesquisa/02); $C_{reg}$ 110–180 N·m/kg **não confirmado** |
| $f_{nó}$, MOR verde por espécie | 0,85; 35 a 55 MPa | faixas da pesquisa/02; o do álamo é de memória |
| Esbeltez $h/d$, $\rho_{verde}$ 850 kg/m³, $f_{forma}$ 0,5 | | **estimativa** |
| Altura do corte | 12 a 20% da altura | **estimativa** |

Dano agregado no vilarejo padrão (semente 7, preset `high`, 46 s, uma execução de cada; varia ±2 pontos
de uma execução para outra):

| Classe | Antes (fase 2) | Fase 3 | Peças soltas por míssil | Vidros quebrados |
|---|---|---|---|---|
| EF1 | 0% | 0% | 0 | 0 |
| EF2 | 18% | 26 a 30% | 10 a 16 | ~70 |
| EF3 | 57% | 65 a 68% | 26 a 46 | ~150 |
| EF4 | 74% | 77 a 83% | 40 a 50 | ~167 |
| EF5 | 88% | 96% | 35 a 45 | 178 (todos) |

O míssil sozinho responde por 1 a 6 pontos (peças soltas por impacto ÷ 770 peças; no EF2, sem o míssil, o
dano medido foi 22%); o resto da diferença é o vidro abrindo a casa. EF1 não muda: o vento de referência das casas não chega ao limiar do vidro.

### 6.7 Folhas e galhos principais (árvores dos modelos prontos)

As árvores vêm de modelos prontos adaptados (`assets/trees`, `tools/blender/prep_tree.py`): cada malha
traz os galhos principais numerados (4 a 5 por árvore, os maiores filhos diretos do tronco por
volume de madeira) e um sorteio fixo por cartão de folha. A física da árvore inteira não mudou de forma
(mesmo corpo, mesma colisão, mesmo `v_fail`, mesmo critério tronco × raiz da seção 6.3); entram três
regras, avaliadas junto com a estrutura (~6 vezes por segundo, `DebrisManager._shed_branches`):

**Desfolha.** A fração da copa que já se foi segue o vento de referência da árvore e nunca desce:

$$L(V) = 0{,}95\left(\frac{V - V_1 s}{V_5 - V_1 s}\right)^{0{,}8},\qquad 0 \le L \le 0{,}95$$

com $V_1 = 26{,}8$ m/s (grau de dano 1 das árvores, "galhos pequenos quebrados"), $V_5$ = 63,9 m/s nas
folhosas e 58,6 m/s nas coníferas (grau de dano 5, "árvores descascadas, só tocos dos galhos
maiores"; escala EF, `docs/pesquisa/02`) e $s$ = 0,92 a 1,08 por árvore. O teto de 0,95, o expoente 0,8
e a faixa de $s$ são **estimativas**. No shader o cartão some quando o sorteio dele fica abaixo de $L$:
a copa perde sempre os mesmos cartões, na mesma ordem, e não pisca. Os cartões que somem num passo
($\Delta L$ × cartões × fração que ainda está presa) saem como partícula de folha (1,6 partículas por
cartão: **estimativa visual**), com o sprite recortado do atlas do modelo, e seguem o vento da simulação
como os outros detritos leves (tempo de resposta 0,12 a 0,2 s: queda de 1,2 a 2 m/s, a de uma folha).

**Galhos principais.** Cada galho tem o seu vento de quebra, estratificado entre 33,1 m/s (grau de
dano 2, "galhos grandes quebrados") e 33,1 × 1,6 = 53 m/s (**estimativa**: no grau de dano 5 só restam
tocos), em ordem sorteada por árvore; sai um por avaliação. O galho some da malha da árvore (bit no
uniform de instância `limbs_gone`) e nasce como corpo rígido com a malha só dele (caixa de comprimento ×
22% de espessura, $C_n$ = 0,29 do HWIND, sem sustentação de placa; entra como pedaço reciclável e
respeita o teto de peças soltas). Massa: $m_{galho} = m_{árvore} \cdot f_{madeira}$, com $f_{madeira}$ a
fração do volume de madeira do modelo que é daquele galho (tubo: área × raio médio / 2, medido no
Blender); a árvore perde essa massa (o teste confere a soma). Árvore que acabou de cair não solta mais
galhos.

**Área de arrasto da copa.** A folhagem que se foi (cartões sumidos e os dos galhos que saíram) leva a
parte de folha do arrasto:

$$A = A_0\left[1 - k\left(1 - (1-L)(1-g)\right)\right],\qquad k = 0{,}5$$

com $g$ a fração dos cartões que estava nos galhos que saíram. $k$ = 0,5 (metade do arrasto da copa
cheia é folha) é **estimativa**: a pesquisa não traz medida de árvore desfolhada. Com $k$ = 0,5 a carga
$V^2 A(V)$ ainda cresce com o vento até a copa nua, com expoente ~1,4 entre 30 e 48 m/s (árvores que se
perfilam ficam entre 1 e 1,5: a carga cresce menos que $V^2$).

**Calibração.** Os ventos de falha da escala EF foram observados em árvores que já perdiam folha e
galho. A resistência da árvore é calibrada no `v_fail` com a área que ela teria naquele vento
($A(v_{fail})$, 60 a 75% de $A_0$), e a carga usa a área do vento do momento (`Fracture.tree_area_at`),
não só a do estado guardado. Assim a árvore cai no mesmo `v_fail` de antes, com o vento subindo devagar
ou chegando de repente (furacão). A primeira versão usava o estado guardado (um passo de atraso) e
calibrava com $A = A_0(1-g)(\dots)$: no furacão de categoria 1 as árvores caíam com 30 m/s, e a carga
quase não crescia entre 30 e 48 m/s. Vento que volta a subir depois de ter caído encontra a copa mais
rala: a árvore aguenta um pouco mais na segunda rajada (é o efeito físico pedido).

| Regra | Limiar | Origem |
|---|---|---|
| Copa começa a ralar | 26,8 m/s × (0,92 a 1,08) | escala EF, árvores, DOD 1; espalhamento **estimativa** |
| Copa quase nua (95%) | 63,9 (folhosa) / 58,6 m/s (conífera) | escala EF, DOD 5; teto de 95% **estimativa** |
| Galhos principais | 33,1 a 53 m/s, um a um | DOD 2; o teto 1,6× é **estimativa** |
| Massa do galho | fração de madeira do modelo × massa da árvore | volume medido no modelo; densidade 850 kg/m³ (a da seção 6.3) |
| Parte de folha do arrasto | 50% | **estimativa** |


## 7. Atmosfera (fase 4)

Nada desta seção entra no vento nem no dano: é o que se vê e se ouve em volta. Os números têm fonte
ou estão marcados como estimativa.

- **Chuva e granizo** (`scripts/fx/rain.gd`, `shaders/compute/volume_composite.comp`): não são
  partículas. O que se desenha é o caminho da gota **em relação à câmera** durante a exposição
  (1/30 s: estimativa): $v_{rel} = u + (0, -w_t, 0) - v_{cam}$, com $u$ o vento que a sonda dá 4 m acima
  da câmera e $w_t$ a velocidade terminal (gota: 8 m/s, dentro da faixa de 6,5 a 9,1 m/s de gotas de 2 a
  5 mm em Gunn & Kinzer, 1949; granizo: 20 m/s, pedra de ~4 cm, faixa do NSSL citada de memória, a
  conferir). A gota é tratada como se já andasse com o vento (o tempo de resposta $\tau = w_t/g$ é de
  ~0,8 s). O risco faz com a vertical o ângulo $\arctan(|u_h|/w_t)$: 45° com 8 m/s de vento, 84° no
  furacão de categoria 5. Os riscos ficam em 3 cilindros (raios de 3, 8,5 e 26 m) com o eixo em
  $v_{rel}$; o raio de visão que faz o ângulo $\theta$ com o eixo encontra o cilindro de raio $\rho$ a
  $t = \rho/\sin\theta$, na coordenada $s = \rho\cot\theta$. Simplificações: um vento só para a tela
  inteira, sem espirro no chão, granizo sem quique. A quantidade de chuva no espaço (30% de fundo,
  cheia em 6 raios do núcleo; cheia no furacão), as rajadas e os episódios de granizo são cenário.
- **Chão molhado**: `rain_wet` sobe em ~9 s de chuva cheia e seca em ~3 min (estimativas); escurece o
  asfalto e a terra e baixa a rugosidade.
- **Raio**: geometria por deslocamento do ponto médio, 2 ou 3 pulsos em ~0,12 s (as descargas de
  retorno reais vêm a cada 40 a 60 ms). **Trovão** atrasado de $d/340$ s.
- **Cabos** (`shaders/spatial/cable.gdshader`): catenária $y = a\,[\cosh(L/2a) - \cosh(x/a)]$ com flecha
  de 2,5% do vão (estimativa: redes de distribuição ficam entre 1 e 3%). O fio gira em torno da corda
  até o arrasto equilibrar o peso: $\tan\theta = \tfrac12 \rho C_d d U^2 / (m g) = U^2/408$ para
  $C_d = 1$, $d$ = 12 mm e $m$ = 0,3 kg/m (cabo de alumínio de baixa tensão: estimativa). A 20 m/s o fio
  já está a 44°. O vão arrebenta quando um dos postes cai; não há tração nem ruptura calculada.
- **Poeira na base do funil** (`dens_sources.comp`): fonte extra na camada de influxo onde o vento
  horizontal passa de 38 m/s (cheia a 56 m/s). Limiares e taxa são ajuste visual: não há medida de
  concentração de detritos por trás.
- **Som**: o volume do rugido cai 6 dB a cada vez que a distância dobra (espalhamento esférico a partir
  de dois raios do núcleo); o resto da mixagem (pesos, tons, U^1,5 do vento) é estimativa de ouvido que
  ninguém ouviu: ver o aviso em [ROADMAP.md](ROADMAP.md).

## 8. O que ainda não é físico

- O vórtice é imposto; não há tempestade-mãe, flutuabilidade nem umidade resolvidas.
- A turbulência é ruído sintético com espectro de Kolmogorov, não vem de uma cascata resolvida.
- Detritos não devolvem quantidade de movimento ao ar (em tornados reais a carga de detritos reduz o
  vento junto ao chão em até metade: Lewellen et al. 2008).
- A quebra é pré-definida (cortes retos em tábuas), não uma fratura calculada; o pedaço não quebra de
  novo, não bate nos outros detritos e some quando o teto de pedaços enche.
- O míssil de vento solta o painel inteiro: não há furo na parede nem dano em árvore, poste ou carro.
- A árvore solta é uma caixa com o arrasto de copa do HWIND e giro amortecido: para a 20–40 m de onde
  caiu, mas não deita os galhos no chão nem se enrosca em casas e cercas como uma copa de verdade.
- Os enfeites da peça que quebra são repartidos entre as tábuas em fatias retas; o vidro não vira caco
  solto (só partícula) e a cobertura da entrada vai inteira para uma tábua.
- O vidro quebra por um limiar de vento por peça, sem distinguir barlavento de sotavento.
- A estrutura da tempestade em volta do funil (nuvem-parede, cauda, fenda clara, cortina de chuva,
  relevo da base) é cenário desenhado, não resolvido: ver a tabela da seção 3.1. A sombra da camada de
  nuvem não chega à cena.
- Onde chove e quando cai granizo é cenário (não há microfísica de nuvem); a chuva atravessa telhados;
  o raio não escolhe o ponto mais alto nem causa dano.

## Referências principais

- Vatistas, Kozel & Mih (1991), *A simpler model for concentrated vortices*, Experiments in Fluids 11.
- Baker & Sterling (2017), *Modelling wind fields and debris flight in tornadoes*, J. Wind Eng. Ind. Aerodyn. 168.
- Fiedler & Rotunno (1986), *A theory for the maximum windspeeds in tornado-like vortices*, J. Atmos. Sci. 43.
- Lee, Samaras & Young (2004), medição de pressão no tornado de Manchester, SD (2003).
- Kosiba & Wurman (2013, 2023), perfis de vento junto ao chão com radar Doppler móvel.
- Wind Science and Engineering Center, Texas Tech (2006), *A Recommended Enhanced Fujita Scale*.
- ASCE/SEI 7-10 e 7-16, *Minimum Design Loads for Buildings and Other Structures*.
- Tachikawa (1983), *Trajectories of flat plates in uniform flow*; Holmes (2004); Lin, Holmes & Letchford (2007).
- Schmidlin et al. (2002), veículos em túnel de vento; Haan et al. (2017).
- Gardiner et al., *ForestGALES* / Peltola et al., *HWIND*: momentos críticos de quebra e tombamento de árvores.
- FEMA P-361 e ICC 500: míssil de ensaio de abrigo (tábua 2×4 de 6,8 kg a 44,7 m/s).
- Stam (1999), *Stable Fluids*; Fedkiw, Stam & Jensen (2001), *Visual Simulation of Smoke*.
- Lewellen, Gong & Lewellen (2008), efeito da carga de detritos na dinâmica do tornado.
- Gunn & Kinzer (1949), *The terminal velocity of fall for water droplets in stagnant air*, J. Meteor. 6.

Lista completa, com URL e marcação do que foi conferido na fonte, em [pesquisa/](pesquisa/).
