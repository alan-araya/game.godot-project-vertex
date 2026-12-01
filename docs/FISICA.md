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
| `wind_jacobi` × N | Equação de Poisson da pressão (20 a 30 iterações) |
| `wind_project` | Subtrai o gradiente de pressão |
| `dens_advect` + `dens_sources` | Condensado, poeira e pó de destroço |
| `light_shadow`, `wind_probe` | Sombra do sol no volume; cópia reduzida para a CPU |

**Relaxamento** ("nudging", a técnica de assimilação de dados da meteorologia):

$$\frac{d\vec{v}}{dt} = \frac{\vec{v}_{alvo} - \vec{v}}{\tau} \qquad \frac{1}{\tau} = k\left(0{,}25 + 0{,}75\,e^{-\rho^2/16}\right)$$

Perto do eixo $\tau \approx 0{,}5$ s e o vórtice é imposto; a mais de ~6 núcleos $\tau \approx 2$ s e o
solver tem tempo de criar esteiras atrás das casas e redemoinhos próprios.

**Autoteste** (`--selftest`, tornado EF3 parado, preset `medium`, medido em 01/12/2026 na RTX 4060 Laptop):

| Verificação | GPU | Modelo | Resultado |
|---|---|---|---|
| Vento tangencial a 40 m, em 0,5 / 1 / 1,5 / 2 / 3 R | erro médio 6,2% | limite 15% | ok |
| Corrente ascendente a 0,8 R e 60 m | 7,1 m/s | 10,3 m/s | ok (positiva) |
| Influxo radial a 1,5 R e 6 m | −7,1 m/s | negativo | ok |
| Divergência RMS depois da projeção | 0,040 1/s | < 5% de $V_{max}/R$ (2,2%) | ok |
| Vento máximo na grade | 56,6 m/s | 0,7 a 1,6 × $V_{max}$ | ok |

O maior erro do perfil (12%) é em 0,5 R: a sonda de 4 m e a difusão numérica arredondam o núcleo.

**Limitação conhecida**: a projeção em grade colocada com Jacobi tira só ~45% da divergência a cada
passo. O que sobra é pequeno (2% da taxa de deformação do vórtice) porque o campo alvo já é quase sem
divergência, mas uma grade escalonada (MAC) faria melhor. Está no roadmap.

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

Dentro da caixa o condensado relaxa para esse equilíbrio (3 1/s para formar, 0,7 1/s para evaporar) e é
carregado pelo vento, com a borda rasgada por ruído. Acima da caixa o raymarch avalia a mesma condição
analiticamente. **Teste**: `_test_funnel`.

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

### 5.2 Partículas

Terra, folhas, lascas e telhas seguem a equação do detrito compacto, linearizada no tempo de resposta:

$$\frac{d\vec{v}}{dt} = \frac{\vec{u}_{vento} - \vec{v}}{\tau} - g\,\hat{y} \qquad \tau = \frac{w_t}{g}$$

com velocidade terminal $w_t$ de 1,5 a 12 m/s. Amostram a mesma textura de velocidade que o solver grava.

## 6. O que ainda não é físico

- O vórtice é imposto; não há tempestade-mãe, flutuabilidade nem umidade resolvidas.
- A turbulência é ruído sintético com espectro de Kolmogorov, não vem de uma cascata resolvida.
- Detritos não devolvem quantidade de movimento ao ar (em tornados reais a carga de detritos reduz o
  vento junto ao chão em até metade: Lewellen et al. 2008).
- Peças não quebram em pedaços menores ao bater.
- Chuva, granizo e a iluminação da tempestade são só cenário.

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
- Stam (1999), *Stable Fluids*; Fedkiw, Stam & Jensen (2001), *Visual Simulation of Smoke*.
- Lewellen, Gong & Lewellen (2008), efeito da carga de detritos na dinâmica do tornado.

Lista completa, com URL e marcação do que foi conferido na fonte, em [pesquisa/](pesquisa/).
