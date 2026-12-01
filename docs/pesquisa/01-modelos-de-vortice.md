# 01 — Modelos analíticos de vórtice (tornado e furacão)

Pesquisa feita em 01/12/2026. Unidades SI, salvo indicação.

**Legenda de confiabilidade (usada nos três arquivos):**

| Marca | Significado |
|---|---|
| **[P]** | Valor/fórmula **publicado ou medido**, conferido por mim na fonte durante esta pesquisa |
| **[L]** | Valor/fórmula da literatura, citado de memória; **não consegui reconferir na fonte** (PDF bloqueado, pago ou não encontrado) |
| **[D]** | **Derivado por mim** (álgebra/integração a partir das fórmulas do modelo) |
| **[E]** | **Estimativa minha** (ordem de grandeza, calibração ou receita prática) |

Notação: $r$ raio, $z$ altura, $v_t$ tangencial, $v_r$ radial (negativo = para dentro), $w$ vertical, $R_c$ raio do núcleo (raio de vento máximo), $V_{max}$ tangencial máxima, $\Gamma_\infty$ circulação longe do eixo, $\rho$ densidade do ar, $\nu$ viscosidade (turbulenta) efetiva.

---

## 1. Equilíbrio ciclostrófico (base de todos os campos de pressão)

$$\frac{\partial p}{\partial r} = \rho\,\frac{v_t^2}{r} \qquad\Rightarrow\qquad p(r) = p_\infty - \rho\int_r^\infty \frac{v_t^2}{r'}\,dr'$$

Déficit central: $\Delta p_0 = p_\infty - p(0) = k_p\,\rho\,V_{max}^2$, onde $k_p$ depende do perfil:

| Perfil | $k_p = \Delta p_0/(\rho V_{max}^2)$ | Origem |
|---|---|---|
| Rankine | 1,000 | [P] (Lee et al. 2004 usam $V_{max}=\sqrt{\Delta p/\rho}$) |
| Vatistas $n=2$ | $\pi/2 = 1{,}571$ | [D] |
| Burgers-Rott / Lamb-Oseen | $\ln 2 / 0{,}6382^2 = 1{,}702$ | [D] |
| Vatistas $n=1$ (Scully) | 2,000 | [D] |

O equilíbrio ciclostrófico **não vale** na camada de canto (junto ao chão); lá o gradiente de pressão é parecido, mas $v_t$ é reduzido pelo atrito e surge influxo radial (seção 9).

---

## 2. Rankine (combinado)

$$v_t(r) = \begin{cases} V_{max}\,\dfrac{r}{R_c} & r \le R_c \\[2mm] V_{max}\,\dfrac{R_c}{r} & r > R_c \end{cases} \qquad v_r = 0,\quad w = 0$$

$$p(r) - p_\infty = \begin{cases} -\rho V_{max}^2\left(1 - \dfrac{r^2}{2R_c^2}\right) & r \le R_c \\[2mm] -\dfrac{\rho V_{max}^2 R_c^2}{2 r^2} & r > R_c \end{cases}$$

- $\Gamma_\infty = 2\pi R_c V_{max}$. Metade do déficit está no núcleo, metade fora. [D]
- **Rankine modificado**: $v_t = V_{max}(R_c/r)^{\alpha}$ para $r>R_c$, com $\alpha \approx 0{,}5$–$0{,}7$ observado por radar móvel (DOW) em tornados reais, em vez de $\alpha=1$. [L]
- Problema para simulação: derivada descontínua em $R_c$ (bico). Use Vatistas ou Burgers-Rott para um campo suave.

## 3. Burgers-Rott (uma célula, estacionário, solução exata de Navier-Stokes)

$$v_r = -a\,r \qquad w = 2\,a\,z \qquad v_t = \frac{\Gamma_\infty}{2\pi r}\left[1 - \exp\!\left(-\frac{a r^2}{2\nu}\right)\right]$$

Com $r_0 = \sqrt{2\nu/a}$: máximo em $R_c = 1{,}1209\,r_0$, $V_{max} = 0{,}6382\,\Gamma_\infty/(2\pi r_0) = 0{,}7153\,\Gamma_\infty/(2\pi R_c)$. [L, valores clássicos]

**Forma paramétrica pronta para código** [D]:

$$v_t(r) = 1{,}3979\;V_{max}\,\frac{R_c}{r}\left[1 - \exp\!\left(-1{,}2564\,\frac{r^2}{R_c^2}\right)\right]$$

Pressão [P — forma usada em Lee, Samaras & Young 2004, eq. 5]:

$$p(r,z) = p(0,0) + \rho\int_0^r \frac{v_t^2}{r'}\,dr' - \frac{\rho a^2}{2}\left(r^2 + 4z^2\right)$$

Parâmetros ajustados ao tornado F4 de Manchester/SD (24/06/2003) [P]: $p(0,0)=858$ hPa, $\nu = 10\ \mathrm{m^2/s}$, $a = 1{,}5\times10^{-2}\ \mathrm{s^{-1}}$ (o que dá $r_0 = 36{,}5$ m e $R_c \approx 41$ m [D], coerente com os 45 m medidos). O artigo imprime $\Gamma = 2{,}6\times10^{6}\ \mathrm{m^2/s}$, que **não fecha** com $V_{max}=92$ m/s e $R_c=45$ m (isso dá $\Gamma_\infty \approx 3{,}6\times10^{4}\ \mathrm{m^2/s}$ [D]); trate o valor impresso como suspeito.

Limitações: $v_r$ e $w$ crescem sem limite com $r$ e $z$; não há camada limite. Usar só perto do núcleo e multiplicar por um envelope em $z$.

## 4. Lamb-Oseen (vórtice viscoso em decaimento, sem fluxo radial/vertical)

$$v_t(r,t) = \frac{\Gamma_\infty}{2\pi r}\left[1 - \exp\!\left(-\frac{r^2}{4\nu t}\right)\right] \qquad v_r = w = 0 \qquad R_c(t) = 2{,}2418\sqrt{\nu t}$$

Mesmo perfil radial do Burgers-Rott (troque $2\nu/a$ por $4\nu t$). Útil para a **fase de dissipação**: o núcleo alarga com $\sqrt{t}$ e $V_{max}\propto 1/\sqrt{t}$. [L, clássico]

## 5. Sullivan (duas células: descida no eixo, subida em anel)

Com $x = a r^2/(2\nu)$ [L — Sullivan 1959; não reconferi no original]:

$$v_r = -a\,r + \frac{6\nu}{r}\left(1 - e^{-x}\right) \qquad w = 2\,a\,z\left(1 - 3e^{-x}\right)$$

$$v_t = \frac{\Gamma_\infty}{2\pi r}\,\frac{H(x)}{H(\infty)} \qquad H(x) = \int_0^x \exp\!\left[-s + 3\int_0^s \frac{1 - e^{-\tau}}{\tau}\,d\tau\right] ds \qquad H(\infty) \approx 37{,}905$$

$$p(r,z) = p(0,0) + \rho\int_0^r\frac{v_t^2}{r'}dr' - \frac{\rho a^2}{2}(r^2 + 4z^2) - \frac{18\rho\nu^2}{r^2}\left(1 - e^{-x}\right)^2$$

Propriedades úteis:

| Grandeza | Valor | Origem |
|---|---|---|
| Descida ($w<0$) para | $x < \ln 3 = 1{,}099$, isto é $r < 1{,}048\,r_0 \approx 0{,}42\,R_c$ | [D] |
| $v_r = 0$ (parede do núcleo) em | $x = 2{,}821$, $r = 1{,}680\,r_0 \approx 0{,}67\,R_c$ | [D] |
| $v_t$ máximo em | $x \approx 6{,}238$, $R_c \approx 2{,}498\,r_0$ | [L] |
| No eixo | $w = -4az$ (descida duas vezes mais forte que a subida distante) | [D] |

Implementação: $H(x)$ não tem forma fechada. Pré-calcule uma LUT 1D (textura de 256 amostras, $x\in[0,30]$) e amostre no compute shader.

## 6. Vatistas (família algébrica, barata em GPU)

$$v_t(r) = V_{max}\;\frac{2^{1/n}\,(r/R_c)}{\left[1 + (r/R_c)^{2n}\right]^{1/n}}$$

[L — Vatistas, Kozel & Mih 1991]. O máximo cai em $r=R_c$ para todo $n$ [D]. $n=1$: Scully/Kaufmann; $n=2$: muito próximo de Burgers-Rott/Lamb-Oseen; $n\to\infty$: Rankine.

Pressão em forma fechada [D]:

$$n=1:\quad p - p_\infty = -\frac{2\rho V_{max}^2}{1 + (r/R_c)^2} \qquad\qquad n=2:\quad p - p_\infty = -\rho V_{max}^2\left[\frac{\pi}{2} - \arctan\!\left(\frac{r^2}{R_c^2}\right)\right]$$

**Recomendação [E]:** Vatistas $n=2$ para o campo tangencial de base (sem exponencial, sem LUT, pressão analítica).

## 7. Baker & Sterling (2017) — modelo de engenharia com $v_r$, $v_t$, $w$ e pressão acoplados

> **Aviso:** o PDF aberto da Universidade de Birmingham devolveu HTTP 403. As fórmulas abaixo são as que lembro do artigo [L]; conferi por conta própria que elas são **mutuamente consistentes** (continuidade e conservação de momento angular) [D]. A forma da velocidade radial e a definição $S = V_m/U_m$ aparecem em citações secundárias [P]. Confira no artigo (DOI 10.1016/j.jweia.2017.06.017) antes de publicar qualquer coisa baseada nelas.

Normalização: $\bar r = r/r_m$, $\bar z = z/z_m$, velocidades divididas por $U_m$ (módulo da velocidade radial máxima, que ocorre em $r=r_m$, $z=z_m$), $\delta = z_m/r_m$.

$$\bar U = \frac{v_r}{U_m} = -\frac{4\,\bar r\,\bar z}{(1+\bar r^2)(1+\bar z^2)}$$

$$\bar W = \frac{w}{U_m} = \frac{4\,\delta\,\ln(1+\bar z^2)}{(1+\bar r^2)^2}$$

$$\bar V = \frac{v_t}{U_m} = \frac{K\,\bar r^{\,\gamma-1}\left[\ln(1+\bar z^2)\right]^{\gamma/2}}{(1+\bar r^2)^{\gamma/2}} \qquad \overset{\gamma=2}{=} \qquad \frac{K\,\bar r\,\ln(1+\bar z^2)}{1+\bar r^2}$$

- Swirl ratio do modelo: $S = V_m/U_m$ ($V_m$ = tangencial máxima em $z=z_m$). Para $\gamma=2$: $S = K\ln 2/2 = 0{,}347\,K$. **Não é** a mesma definição da câmara de Ward (seção 8).
- $\bar W$ sai da continuidade a partir de $\bar U$; $\bar r\bar V$ é função só da função de corrente $\psi\propto \bar r^2\ln(1+\bar z^2)/(1+\bar r^2)$, isto é, o momento angular é conservado ao longo das linhas de corrente. [D]

Pressão ($\gamma=2$), $\bar P = (p - p_\infty)/(\rho U_m^2)$, obtida da equação de momento radial invíscida [D, coincide com a forma do artigo que lembro]:

$$\bar P = -\frac{8\,\bar r^2\bar z^2}{(1+\bar r^2)^2(1+\bar z^2)^2} \;-\; \frac{4{,}15\,S^2\left[\ln(1+\bar z^2)\right]^2}{1+\bar r^2} \;-\; \frac{4\ln(1+\bar z^2)\,(1-\bar z^2)}{(1+\bar r^2)^2(1+\bar z^2)^2}$$

Limitações (importantes para o jogo): $v_t = 0$ no chão e cresce com $\ln(1+\bar z^2)$ sem limite; não reproduz o máximo perto do solo nem duas células. Bom para: influxo radial + subida coerentes e baratos. Os próprios autores publicaram depois uma versão de duas células.

**Valores de partida [E]:** $r_m = R_c$; $z_m = 10$–$30$ m (altura do influxo máximo); $U_m = V_{max}/S$ com $S = 1$–$3$; corte $\ln(1+\bar z^2)$ em $\bar z \approx 3$–$5$ para não divergir.

## 8. Swirl ratio e a transição 1 vórtice → breakdown → múltiplos vórtices

Definição de câmara (Ward; Church et al. 1979) [P]:

$$S = \frac{r_0\,\Gamma}{2\,Q\,h} = \frac{\tan\theta}{2a}, \qquad a = \frac{h}{r_0}$$

$r_0$ raio do updraft, $h$ profundidade do influxo, $\Gamma$ circulação na entrada, $Q$ vazão volumétrica, $\theta$ ângulo do influxo em relação à direção radial. Em CFD/câmaras modernas: $S = (V_{t0}/V_{r0})/(2 h_0/r_{up})$ [P — Verma & Selvam 2021].

| $S$ (câmara) | Estrutura | Origem |
|---|---|---|
| $\lesssim 0{,}1$ | Sem vórtice concentrado no chão / vórtice laminar fino de uma célula (fotos de Purdue em $S=0{,}1$) | [P] slides Rotunno; limite exato [L] |
| $\approx 0{,}2$–$0{,}4$ | Uma célula com **vortex breakdown** no alto; o breakdown desce conforme $S$ aumenta (foto em $S=0{,}4$) | [P] |
| $\approx 0{,}2$–$0{,}6$ | Faixa com forte gradiente vertical de pressão (pressão no chão não representa o núcleo) | [P] Lee et al. 2004 citando Church & Snow 1984, Pauley 1989 |
| $\approx 0{,}45$ | **Drowned vortex jump**: breakdown logo acima da superfície; ventos mais intensos junto ao chão | [P] via fonte secundária de Church et al. 1979 |
| $0{,}22$ / $0{,}36$ | "Touchdown" do breakdown na câmara do Texas Tech (VorTECH) para razão de aspecto $a=1$ / $a=0{,}5$ | [P] Tang et al. 2018 via Verma & Selvam 2021 |
| $\gtrsim 0{,}5$ | Duas células (descida central até o chão, núcleo largo e turbulento); foto em $S=0{,}5$ e $0{,}8$ | [P] |
| $\approx 0{,}6$–$1{,}0$ | Transição para **2 vórtices secundários** entrelaçados | [L] **não confirmado** |
| $\approx 1{,}0$–$1{,}5$ | 3 vórtices | [L] **não confirmado** |
| $\gtrsim 1{,}5$–$2$ | 4 ou mais (até 6 observados em laboratório) | [L] **não confirmado** |

Os limiares mudam com o número de Reynolds radial e a razão de aspecto; em tornados reais use como guia qualitativo. Lewellen et al. (2000) definem um swirl ratio de canto $S_c = r_c\Gamma_\infty^2/\Upsilon$ ($\Upsilon$ = fluxo de momento angular "perdido" na camada de influxo); os vórtices mais intensos em LES ficam em $S_c \approx 0{,}7$–$1{,}7$ [P — slides Rotunno, citando Lewellen et al. 2000].

Subvórtices de sucção — receita [E], com base em Wurman (2002, Mulhall: núcleo principal de ~500 m de diâmetro a 250 m AGL [P]) e Fujita:

| Parâmetro | Valor sugerido |
|---|---|
| Número $N$ | 2 a 6, conforme tabela acima |
| Raio da órbita | $0{,}6$–$1{,}0\,R_c$ do vórtice pai |
| Raio do núcleo de cada subvórtice | $0{,}1$–$0{,}25\,R_c$ |
| Velocidade de translação na órbita | $\approx 0{,}5\,V_{max}$ do pai |
| Tangencial própria | $0{,}3$–$0{,}6\,V_{max}$ do pai (soma do lado favorável: picos de $1{,}3$–$1{,}6\,V_{max}$) |

## 9. Camada limite e corner flow: por que o vento máximo fica perto do chão

1. No alto: $\partial p/\partial r = \rho v_t^2/r$ (equilíbrio).
2. Junto ao chão o atrito reduz $v_t$, mas $\partial p/\partial r$ é imposto de cima e quase não muda. Sobra uma força para dentro: **influxo radial** em camada rasa.
3. O ar que entra conserva (parte do) momento angular $M = r v_t$ e chega a raios **menores** que o núcleo de cima: $v_t = M/r$ maior. No canto o fluxo vira para cima em jato.
4. O resultado é um vórtice de parede (end-wall) supercrítico embaixo e, acima do breakdown, um vórtice subcrítico mais largo e lento.

| Relação | Valor | Origem |
|---|---|---|
| Acima do breakdown vs. jato de canto | $v_{sub}\approx\tfrac{3}{5}v_{jato}$, $r_{sub}\approx 3\,r_{jato}$; isto é, o vento junto ao chão é $\approx 5/3 = 1{,}67\times$ o de cima | [P] slides Rotunno (Fiedler & Rotunno 1986) |
| Tornados reais (73 casos, radar DOW) | Ventos ~30% mais fortes a 15 m do que nas alturas normalmente amostradas por radar | [P] Kosiba & Wurman 2023 (via Eos) |
| Altura do vento máximo | Abaixo de ~15–20 m AGL em observação e LES | [P] Nolan 2025 (comentário) |
| Profundidade da camada de influxo | ~10–50 m | [L]/[E] |
| Influxo radial de pico junto ao chão | $\lvert v_r\rvert \approx 0{,}3$–$0{,}6\,v_t$ local | [E] |

**Receita de camada limite para o simulador [E]:**

$$v_t(r,z) = v_t^{núcleo}(r_{ef})\;f_{log}(z),\qquad r_{ef} = r\left[1 + c_1 e^{-z/h_{in}}\right]^{-1}$$

$$v_r(r,z) = -\beta\,v_t^{núcleo}(r)\,\frac{z}{h_{in}}\,e^{1 - z/h_{in}}\,g(r),\qquad f_{log}(z) = \min\!\left(1,\frac{\ln(z/z_0)}{\ln(z_{ref}/z_0)}\right)$$

com $h_{in}=10$–$20$ m, $\beta = 0{,}4$, $c_1 = 0{,}3$–$0{,}6$ (contrai o núcleo perto do chão), $z_0 = 0{,}03$–$0{,}3$ m, $z_{ref}=5$ m, $g(r)=1$ fora do núcleo e $\to 0$ no eixo. Obtenha $w$ da continuidade: $w(r,z) = -\int_0^z \frac{1}{r}\frac{\partial (r v_r)}{\partial r}dz'$.

## 10. Fiedler (câmara numérica) e limite termodinâmico de velocidade

- **Câmara de Fiedler**: domínio cilíndrico fechado em rotação sólida $\Omega$, com forçante de empuxo gaussiana no eixo; é o "benchmark" numérico equivalente à câmara de Ward. Forçante adimensional usual: $b(r,z) = 1{,}264\,\exp\{-20[r^2 + (z-0{,}5)^2]\}$, normalizada para que $\int_0^1 b\,dz \approx 0{,}5$ e o limite termodinâmico seja $w = 1$ [L; a integral eu conferi [D]].
- **Limite termodinâmico** (Lilly; Fiedler & Rotunno 1986): $w_{max} \le \sqrt{2\,\mathrm{CAPE}}$ e, por equilíbrio ciclostrófico-hidrostático, $V_{max}$ da mesma ordem. Ex.: CAPE = 2500 J/kg → 71 m/s. [L]
- **Violação do limite**: o jato de canto supercrítico supera o limite; fator teórico $\approx 5/3$ [P, slides] e simulações axissimétricas transientes chegam a ~2× [L, Fiedler 1994]. É a justificativa física para ventos EF5 com CAPE comum.
- Nolan, Almgren & Bell (2000) [P]: os maiores ventos médios ocorrem no regime de alto swirl (duas células), mas o maior pico ocorre no regime de "baixo swirl" próximo ao drowned vortex jump.

## 11. Valores típicos por classe EF

### Medições de déficit de pressão in situ [P — Blair et al. 2008, Tabela 1; Lee et al. 2004]

| Tornado | Ano | Classe | $\Delta p$ (hPa) | Notas |
|---|---|---|---|---|
| St. Louis, MO | 1896 | — | 82 | Barômetro aneroide pessoal (precisão não comprovada) |
| Minneapolis, MN | 1904 | — | 192 | Idem |
| W. Lafayette, IN | 1976 | — | 44 | Idem |
| Pratt, KS | 2002 | F3 | 24 | Sonda HITPR perto do tornado |
| Allison, TX | 1995 | F4 | 55 | Eixo passou a 660 m da sonda |
| Stratford, TX | 2003 | F0 | 40 | Sonda HITPR dentro do núcleo |
| **Manchester, SD** | 2003 | F4 (enfraquecendo) | **100** | 950 → 850 hPa; queda acentuada em ~9 s (t = 75 → 84 s); translação **9,3 m/s**; $R_c$ = **45 m**; $V_{max}$ = 92 m/s (derivada do traço) ou 98 m/s ($\sqrt{\Delta p/\rho}$); funil de 37–48 m de diâmetro |
| **Tulia, TX** | 2007 | dano ~50–60 m/s | **194** | 882 → 688 hPa a 2,6 m AGL em ~3 s; vento de 1 s máximo medido 50,4 m/s a 2,9 m; translação ~17 m/s |

### Estatística de radar móvel [P — Wurman et al. 2021, PNAS, 120 tornados]

- Mediana do vento de pico: ~60 m/s (EF2–EF3); ~20% capazes de dano EF4–EF5.
- Diâmetro mediano do anel de vento máximo: 250–500 m (isto é, $R_c \approx 125$–$250$ m); 10–15% acima de 1 km.
- As classificações por dano ficam 1,2–1,5 categoria (~20 m/s) abaixo do vento medido.
- Translação: de quase estacionário a ~25 m/s [P]; Spencer/SD 1998: 15 m/s [P]. Média climatológica ~13 m/s (30 mph) e recorde ~33 m/s (73 mph, Tri-State 1925) [L].

### Tabela de parâmetros sugeridos para o simulador [E]

Faixas de vento = EF oficial [P]. $\Delta p_0 = k_p\rho V^2$ com $k_p=1{,}0$–$1{,}7$ e $\rho = 1{,}1\ \mathrm{kg/m^3}$ [D]. $R_c$ e translação são **estimativas** (não há relação fixa entre EF e tamanho; tornados estreitos e violentos existem — Manchester tinha $R_c = 45$ m).

| EF | Rajada 3 s (m/s) | $R_c$ típico (m) | Translação (m/s) | $\Delta p_0$ (hPa) | $S$ efetivo / estrutura |
|---|---|---|---|---|---|
| EF0 | 29–38 | 10–50 | 5–15 | 9–27 | 0,1–0,4; uma célula |
| EF1 | 38–49 | 20–80 | 5–18 | 16–45 | 0,2–0,5; uma célula |
| EF2 | 50–60 | 30–150 | 8–20 | 27–67 | 0,3–0,8; breakdown baixo |
| EF3 | 61–74 | 50–250 | 8–22 | 41–102 | 0,5–1,2; duas células, 2–3 subvórtices possíveis |
| EF4 | 74–89 | 80–400 | 10–25 | 60–148 | 0,8–2; multivórtice comum |
| EF5 | > 89 (até ~135) | 100–800 | 10–25 | 89–340 | > 1; multivórtice |

Vento em relação ao solo: $\vec v_{solo} = \vec v_{vórtice} + \vec V_{transl}$; o lado direito da trajetória (hemisfério norte, rotação ciclônica) recebe $V_{max} + V_{transl}$ e o esquerdo $V_{max} - V_{transl}$.

## 12. Furacão: perfil de Holland (1980)

[P — fórmulas conferidas na documentação do ADCIRC (modelo GAHM), que reproduz Holland 1980]

$$p(r) = p_c + (p_n - p_c)\,\exp\!\left[-\left(\frac{R_{max}}{r}\right)^{B}\right]$$

$$V_g(r) = \sqrt{V_{max}^2\left(\frac{R_{max}}{r}\right)^{B}\exp\!\left[1 - \left(\frac{R_{max}}{r}\right)^{B}\right] + \left(\frac{r f}{2}\right)^2} \;-\; \frac{r f}{2}$$

$$V_{max} = \sqrt{\frac{B\,(p_n - p_c)}{\rho\,e}} \qquad\Longleftrightarrow\qquad B = \frac{\rho\,e\,V_{max}^2}{p_n - p_c} \qquad f = 2\Omega\sin\varphi,\ \ \Omega = 7{,}292\times10^{-5}\ \mathrm{s^{-1}}$$

| Parâmetro | Faixa | Origem |
|---|---|---|
| $B$ | 1 a 2,5 (USACE: mais comum 1,5–2,5; $B=1$ é limite inferior) | [P] |
| $R_{max}$ | 10–60 km (intensos e compactos: 10–25 km) | [L] |
| $p_n - p_c$ | 20–100 hPa (Cat. 5: > 80 hPa) | [L] |
| $\rho$ | 1,15 kg/m³ | [L] |
| Vento de superfície (10 m) / vento gradiente | 0,8–0,9 sobre o mar; 0,6–0,75 em terra | [L] |
| Ângulo de influxo na superfície | 20°–25° para dentro | [L] |

Exemplo [D]: $\Delta p = 70$ hPa, $B=1{,}5$, $\rho=1{,}15$ → $V_{max} = \sqrt{1{,}5\times7000/(1{,}15\times2{,}718)} = 58$ m/s.

$B$ maior concentra o vento perto de $R_{max}$ (pico mais estreito) [P — Willoughby & Rahn 2004]. Assimetria: some uma fração (0,5–1,0) da velocidade de translação ao lado direito.

## 13. Perfil vertical na camada limite atmosférica

**Logarítmico** ($\kappa = 0{,}4$, $d$ = deslocamento do plano zero):

$$U(z) = \frac{u_*}{\kappa}\ln\!\left(\frac{z - d}{z_0}\right) \qquad\Rightarrow\qquad \frac{U(z_1)}{U(z_2)} = \frac{\ln(z_1/z_0)}{\ln(z_2/z_0)}$$

**Lei de potência**: $U(z) = U_{ref}\,(z/z_{ref})^{\alpha}$.

| Terreno | $z_0$ (m) | Expoente (rajada 3 s, ASCE 7) | $z_g$ (m) | Origem |
|---|---|---|---|---|
| Mar aberto / lâmina d'água (Exp. D) | 0,0002–0,005 | 1/11,5 | 213 | [L] |
| Campo aberto, pasto (Exp. C) | 0,01–0,03 | 1/9,5 | 274 | [L]; $z_0 = 0{,}01$ usado por Schmidlin et al. [P] |
| Subúrbio, vilarejo arborizado (Exp. B) | 0,3 | 1/7 | 366 | [L] |
| Floresta / centro urbano | 1,0–2,0 | — | — | [L] |

Coeficiente de exposição ASCE 7: $K_z = 2{,}01\,(z/z_g)^{2/\alpha}$ com $\alpha = 7;\ 9{,}5;\ 11{,}5$ (para $z \ge 4{,}6$ m) [L].

Conversão usada por Schmidlin et al. [P]: vento a 1 m → 10 m com $z_0 = 0{,}01$ m multiplica por $\ln(1000)/\ln(100) = 1{,}5$ (52–81 m/s a 1 m ≈ 75–120 m/s a 10 m). **Em tornado essa conversão não vale**: o máximo está perto do chão (seção 9).

---

## Fontes

Conferidas nesta pesquisa:

- Lee, J. J., Samaras, T. M., Young, C. R. (2004). *Pressure measurements at the ground in an F-4 tornado*. 22nd Conf. on Severe Local Storms, AMS, paper 15.3. https://ams.confex.com/ams/pdfpapers/81700.pdf
- Blair, S. F., Deroche, D. R., Pietrycha, A. E. (2008). *In situ observations of the 21 April 2007 Tulia, Texas tornado*. E-Journal of Severe Storms Meteorology 3(3). https://ejssm.org/archives/wp-content/uploads/2021/09/vol3-3.pdf
- Rotunno, R. *Fluid Dynamics of Tornadoes* (slides das aulas 2 e 5). https://www2.mmm.ucar.edu/people/rotunno/Papers/FluidDynamicsTornadoes2.pdf e https://www2.mmm.ucar.edu/people/rotunno/Papers/FluidDynamicsTornadoes5.pdf
- Verma, S., Selvam, R. P. (2021). *CFD model validation with experimental tornado wind field...* Wind and Structures 33(5). https://par.nsf.gov/servlets/purl/10335509
- Nolan, D. S., Almgren, A. S., Bell, J. B. (2000). *Studies of the relationship between environmental forcing and the structure and dynamics of tornado-like vortices*. https://www.osti.gov/servlets/purl/782526
- ADCIRC. *Generalized Asymmetric Holland Model* (reproduz Holland 1980). https://adcirc.github.io/adcirc/user_guide/model_configuration/meteorological_forcing/generalized_asymmetric_holland_model.html
- Wurman, J., Kosiba, K., White, T., Robinson, P. (2021). *Supercell tornadoes are much stronger and wider than damage-based ratings indicate*. PNAS 118. https://ui.adsabs.harvard.edu/abs/2021PNAS..11821535W (resumo)
- Kosiba, K., Wurman, J. (2023). *The strongest winds in tornadoes are very near the ground*. Commun. Earth Environ. Cobertura: https://eos.org/articles/tornadoes-fastest-winds-howl-close-to-the-ground
- Nolan, D. (2025). Comentário ao artigo acima. EJSSM. https://ejssm.com/ojs/index.php/site/article/view/97
- Baker, C. J., Sterling, M. (2017). *Modelling wind fields and debris flight in tornadoes*. JWEIA 168, 312–321. Página: https://research.birmingham.ac.uk/en/publications/modelling-wind-fields-and-debris-flight-in-tornadoes/ — PDF (403 no acesso automático): https://research.birmingham.ac.uk/files/41983938/No.64.pdf
- Schmidlin, T. et al. (2002). *Wind speeds required to upset vehicles* (conversão log). https://ams.confex.com/ams/pdfpapers/50675.pdf

Citadas de memória (não reconferidas; ver marcas [L]):

- Church, C. R., Snow, J. T., Baker, G. L., Agee, E. M. (1979). *Characteristics of tornado-like vortices as a function of swirl ratio*. J. Atmos. Sci. 36, 1755–1776. https://doi.org/10.1175/1520-0469(1979)036<1755:COTLVA>2.0.CO;2
- Sullivan, R. D. (1959). *A two-cell vortex solution of the Navier-Stokes equations*. J. Aerospace Sci. 26, 767–768.
- Vatistas, G. H., Kozel, V., Mih, W. C. (1991). *A simpler model for concentrated vortices*. Exp. Fluids 11, 73–76. https://doi.org/10.1007/BF00198434
- Fiedler, B. H., Rotunno, R. (1986). *A theory for the maximum windspeeds in tornado-like vortices*. J. Atmos. Sci. 43, 2328–2340.
- Fiedler, B. H. (1994). *The thermodynamic speed limit and its violation in axisymmetric numerical simulations of tornado-like vortices*. Atmosphere-Ocean 32, 335–359.
- Lewellen, D. C., Lewellen, W. S., Xia, J. (2000). *The influence of a local swirl ratio on tornado intensification near the surface*. J. Atmos. Sci. 57, 527–544.
- Holland, G. J. (1980). *An analytic model of the wind and pressure profiles in hurricanes*. Mon. Wea. Rev. 108, 1212–1218.
- Wurman, J. (2002). *The multiple-vortex structure of a tornado*. Wea. Forecasting 17, 473–505.
- ASCE/SEI 7-16 e 7-22, *Minimum Design Loads and Associated Criteria for Buildings and Other Structures* (expoentes e $z_g$). https://www.asce.org/publications-and-news/asce-7
