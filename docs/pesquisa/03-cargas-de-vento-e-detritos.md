# 03 — Cargas de vento sobre objetos e voo de detritos

Pesquisa feita em 01/12/2026. Legenda: **[P]** publicado e conferido na fonte nesta pesquisa; **[L]** literatura citada de memória, não reconferida; **[D]** derivado por mim; **[E]** estimativa minha.

---

## 1. Pressão dinâmica e densidade do ar

$$q = \tfrac12\,\rho\,V^2 \qquad\qquad \rho = \frac{p}{R_d\,T},\quad R_d = 287{,}05\ \mathrm{J\,kg^{-1}K^{-1}}$$

| Condição | $\rho$ (kg/m³) |
|---|---|
| Nível do mar, 15 °C, 1013 hPa | 1,225 |
| 30 °C, 1013 hPa | 1,165 |
| Planícies (950 hPa, 30 °C) — ambiente de Manchester/SD | 1,09 |
| Dentro do núcleo com $\Delta p$ = 100 hPa (850 hPa, ~22 °C após expansão adiabática) | 1,00 |
| Furacão (convenção Holland) | 1,15 |

[D]. Dentro do núcleo a densidade cai ~8–10%: $T = T_0 (p/p_0)^{(\gamma-1)/\gamma}$ [P — Lee et al. 2004, eq. 1].

| $V$ (m/s) | mph | $q$ (Pa), $\rho = 1{,}225$ | EF |
|---|---|---|---|
| 30 | 67 | 551 | EF0 |
| 40 | 89 | 980 | EF1 |
| 50 | 112 | 1531 | EF2 |
| 60 | 134 | 2205 | EF2/3 |
| 75 | 168 | 3445 | EF4 |
| 90 | 201 | 4961 | EF5 |
| 100 | 224 | 6125 | EF5 |
| 135 | 302 | 11.163 | recorde de radar |

Forma do ASCE 7 (SI) [L]: $q_z = 0{,}613\,K_z K_{zt} K_d K_e\,V^2$ (N/m², $V$ em m/s; 0,613 = ½ × 1,225).

**Ar carregado de detritos/poeira** — Lewellen, Gong & Lewellen (2008, LES com detritos finos) [P, resumo]: perto do chão e no canto do vórtice a **carga mássica** (kg de detrito / kg de ar) pode passar bem de 1; a velocidade média de pico do ar pode cair até **pela metade**; o momento total (ar + detrito) pode subir ou cair bastante.

$$\rho_{ef} = \rho_{ar}\,(1 + L_d), \qquad L_d = \frac{\phi_v\,\rho_{sólido}}{\rho_{ar}}$$

| Meio | Fração de volume $\phi_v$ | $L_d$ | $\rho_{ef}$ (kg/m³) | Origem |
|---|---|---|---|---|
| Ar limpo | 0 | 0 | 1,2 | — |
| Chuva forte (100 mm/h, ~5 g/m³ de água) | $5\times10^{-6}$ | 0,004 | 1,205 | [E] desprezível |
| Nuvem de poeira visível | $10^{-4}$ | 0,2 | 1,45 | [E] |
| Canto do vórtice sobre solo solto/areia | $5\times10^{-4}$–$10^{-3}$ | 1–2 | 2,4–3,6 | [E], coerente com "bem acima de 1" [P] |

Regra para o jogo [E]: força sobre objetos grandes $\propto \rho_{ef}V_{ar}^2$; reduza a velocidade do ar por $1/\sqrt{1+L_d}$ onde a carga é alta (conserva fluxo de energia) e limite $L_d \le 2$.

---

## 2. Forças aerodinâmicas e coeficientes

$$F_D = q\,C_D\,A_{ref} \qquad F_L = q\,C_L\,A_{ref} \qquad \vec F = \tfrac12\rho\,C\,A\,\lvert\vec V_{rel}\rvert\,\vec V_{rel},\quad \vec V_{rel} = \vec V_{ar} - \vec V_{obj}$$

Coeficientes de arrasto (valores clássicos de mecânica dos fluidos, Hoerner / livros-texto) [L]:

| Forma | $C_D$ | $A_{ref}$ | Observação |
|---|---|---|---|
| Esfera lisa, subcrítico ($Re < 2\times10^5$) | 0,47 | $\pi d^2/4$ | |
| Esfera, supercrítico ($Re > 4\times10^5$) | 0,1–0,2 | $\pi d^2/4$ | a 50 m/s, $d > 0{,}1$ m já é supercrítico |
| Esfera rugosa / pedra irregular | 0,5–1,0 | projeção | usar 0,6 |
| Cubo, face para o vento | 1,05 | $\ell^2$ | |
| Cubo, aresta para o vento (45°) | 0,80 | $\ell^2$ | |
| Cubo tombando (média de orientações) | ~0,8–1,0 | $\ell^2$ | |
| Placa quadrada normal ao fluxo | 1,17 | $\ell^2$ | |
| Placa retangular longa (2D) normal | 1,98–2,0 | área | |
| Placa paralela ao fluxo (atrito) | 0,01–0,1 | área | |
| Cilindro circular longo, subcrítico | 1,2 | $d\,L$ | |
| Cilindro circular, supercrítico | 0,3–0,7 | $d\,L$ | |
| Cilindro finito $L/d = 5$ | 0,74 | $d\,L$ | |
| Barra de seção quadrada/retangular (tábua, viga) de lado | 2,0 | lado × $L$ | |
| Barra de topo (voando como lança) | 0,8–1,0 | seção | |
| Pessoa em pé | $C_D A \approx 0{,}6$–$0{,}9\ \mathrm{m^2}$ | — | |
| Copa de árvore em vento forte | 0,2–0,4 | área da copa | HWIND: 0,29 [P] |

Prédios e prismas apoiados no chão (ASCE 7, sistema principal) [L]:

| Superfície | $C_p$ |
|---|---|
| Parede de barlavento | +0,8 |
| Parede de sotavento ($L/B \le 1$) | −0,5 |
| Paredes laterais | −0,7 |
| Telhado plano/baixa inclinação, faixa de 0 a $h/2$ da borda de barlavento | −0,9 |
| Telhado, restante | −0,5 a −0,3 |
| Fator de rajada $G$ | 0,85 |

Arrasto global de uma casa-caixa ≈ $q\,G\,(0{,}8 + 0{,}5)\,A_{frontal} \approx 1{,}1\,q\,A_{frontal}$ [D].

Carro (≈ 1500 kg; frontal 2,2 m², lateral 6,3 m², planta 8,1 m²):

| Situação | Coeficiente | Origem |
|---|---|---|
| Arrasto frontal | $C_D = 0{,}28$–$0{,}35$ (sobre 2,2 m²) | [L] |
| Vento de lado (90°) | $C_D \approx 1{,}0$ (sobre a área lateral) | [E], calibrado em Fujita/Schmidlin |
| Sustentação com vento de lado | $C_L \approx 0{,}5$ (sobre a área em planta) | [E], calibrado em Haan/Schmidlin |
| Direção mais desfavorável | 140° (traseira-lateral) no sedã; 50° e 140° na minivan | [P] Schmidlin et al. |

Placa plana com ângulo de ataque $\alpha$ (modelo quase-estático usado em detritos tipo placa; Tachikawa 1983; Holmes, Letchford & Lin 2006) [L, **não reconferido**]:

$$C_N(\alpha) \approx \begin{cases} 1{,}7\,\dfrac{\alpha}{40^\circ} & \alpha < 40^\circ \\[2mm] 1{,}15\text{–}1{,}2 & 40^\circ \le \alpha \le 90^\circ \end{cases} \qquad C_D = C_N\sin\alpha + C_{D0},\quad C_L = C_N\cos\alpha,\quad C_{D0}\approx 0{,}1$$

Centro de pressão a partir da borda de ataque: $x_{cp}/\ell \approx 0{,}3 - 0{,}22\,(\alpha/38^\circ)$ para $\alpha < 38^\circ$ (medido do centro: desloca-se da frente para o meio), e no centro para $\alpha$ grande [L]. Alternativa de asa fina para ângulos pequenos: $C_L = 2\pi\sin\alpha$ até o estol (~10–15°) [L].

---

## 3. Sucção no telhado — coeficientes do ASCE 7

Pressão de projeto em componentes e revestimentos [L, forma padrão]:

$$p = q_h\left[(GC_p) - (GC_{pi})\right]$$

$q_h$ na altura média do telhado; sinal negativo = sucção (para fora).

### 3.1 Pressão interna $GC_{pi}$ [L]

| Classificação | $GC_{pi}$ |
|---|---|
| Edificação fechada | ±0,18 |
| Parcialmente fechada (janela/porta de barlavento rompida) | ±0,55 |
| Aberta | 0,00 |
| ASCE 7-22, cap. 32 (cargas de **tornado**), edificação "fechada" | +0,55 / −0,18 (a norma já assume que a queda de pressão atmosférica e os detritos pressurizam o interior) |

### 3.2 $GC_p$ de telhado, área efetiva ≤ 1 m² ($h \le 18$ m)

| Telhado | Zona | ASCE 7-10 | ASCE 7-16 | Origem |
|---|---|---|---|---|
| Plano (≤ 7°) | 1 (campo) | −1,0 | −1,7 (e −0,9 na zona 1′ central) | 7-10 [L]; 7-16 [P] via SPRI |
| Plano | 2 (borda) | **−1,8** | **−2,3** | [P] AWC/Structure 2018 |
| Plano | 3 (canto) | −2,8 | −3,2 (uma apresentação cita −3,0) | [L] / [P parcial] |
| Duas águas 7°–20° | 1 (campo) | −0,9 | −2,0 | [L] |
| Duas águas 7°–20° | 2 (borda/cumeeira) | **−1,7** | **−3,0** (2n, 2r) | [P] AWC |
| Duas águas 7°–20° | 3 (canto) | −2,6 | −3,6 (3r) | [L] |
| Duas águas 20°–27° | 2 | **−1,7** | **−2,5** (2n, 2r) | [P] AWC |
| Duas águas 27°–45° | 2 | **−1,2** | **−2,0** (2n) | [P] AWC |
| Quatro águas 7°–20° | 2 | **−1,7** | **−2,4** (2r) | [P] AWC |
| Quatro águas 20°–27° | 2 | **−1,7** | **−2,0** (2e, 2r) | [P] AWC |
| Quatro águas 27°–45° | 2 | — | **−2,7** (2r) | [P] AWC |
| Qualquer, pressão positiva | todas | +0,3 a +0,5 (até +0,9 em 27°–45°) | idem | [L] |
| **Beirais** (duas águas 7°–27°, 7-10) | borda / canto | −2,2 / −3,7 | maiores | [L] |
| Paredes | zona 4 / zona 5 (cantos) | −1,1 / −1,4 ; +1,0 | idem | [L] |

Largura das zonas de borda/canto (7-10): $a = \min(0{,}1\,B;\ 0{,}4\,h)$, não menor que $0{,}04\,B$ ou 0,9 m [L]. Telhado de quatro águas sofre menos que o de duas águas (o ASCE 7-16 finalmente reflete isso) [P].

Exemplo de ordem de grandeza publicado [P — AWC]: 140 mph (62,6 m/s), 4,6 m de altura, Exposição C, zona 2: −68,2 psf (−3,27 kPa) no 7-10 e −115,3 psf (−5,52 kPa) no 7-16 para duas águas 7°–20°.

**Para o simulador [E]:** guarde por telha/painel um $C_p$ local: campo −1,0; faixa de borda e cumeeira −1,8; cantos −2,6; beiral −2,2 a −3,7 (some a pressão positiva de baixo do beiral, +0,8). Use $GC_{pi} = +0{,}18$ com a casa íntegra e $+0{,}55$ depois que uma abertura de barlavento romper. Falha quando $q\,(|GC_p| + GC_{pi}) >$ resistência.

---

## 4. Queda de pressão do núcleo: casa selada × ventilada

Carga adicional por diferença de pressão estática quando o núcleo passa:

$$\Delta p_{estrut}(t) = p_{int}(t) - p_{ext}(t), \qquad p_{ext}(t) = p_\infty - \Delta p_0\,g\!\left(\frac{\lvert \vec x - \vec x_c(t)\rvert}{R_c}\right)$$

Equalização por frestas (orifício, compressão isentrópica) [L, modelo padrão de pressão interna]:

$$\frac{dp_{int}}{dt} = \frac{\gamma\,p_0}{V_{casa}}\;C_o\,A_o\;\mathrm{sgn}(p_{ext}-p_{int})\sqrt{\frac{2\,\lvert p_{ext}-p_{int}\rvert}{\rho}}$$

$\gamma = 1{,}4$; $C_o \approx 0{,}6$; $A_o$ = área efetiva de vazamento.

| Caso | $A_o$ | Comportamento | Origem |
|---|---|---|---|
| Perfeitamente selada | 0 | $\Delta p_{estrut} = \Delta p_0$ inteiro (100 hPa = 10 kPa ≈ 1 tf/m², maior que qualquer carga de vento; nenhuma casa resiste) | [D] |
| Casa real "fechada" | 0,05–0,15 m² | equaliza parcialmente; ver conta abaixo | [L] para $A_o$ |
| Janela quebrada / porta aberta | 1–2 m² | equaliza em < 0,5 s; a carga estática some, mas $GC_{pi}$ sobe para +0,55 | [D] |

Conta de verificação [D/E] com dados de Manchester [P]: queda de ~100 hPa em ~9 s ≈ 1100 Pa/s. Casa de 500 m³, $A_o = 0{,}1$ m². Para manter 1100 Pa/s de equalização é preciso uma diferença de ~2,6 kPa: $dp/dt = (1{,}4\times10^5/500)\times0{,}6\times0{,}1\times\sqrt{2\times2600/1{,}2} \approx 1100$ Pa/s. Ou seja, **uma casa comum fica com ~2–3 kPa de pressão interna a mais no pico**, da mesma ordem da sucção aerodinâmica nos cantos do telhado a 45 m/s. Em Tulia (194 hPa em ~3 s [P]) a defasagem seria muito maior.

Conclusões práticas:

- O efeito estático **soma** à sucção aerodinâmica e ajuda a explicar telhados "explodindo" no núcleo; mas a casa não explode só por isso: o vento e os detritos abrem a envoltória antes.
- "Abrir as janelas" não ajuda: aumenta $GC_{pi}$ de 0,18 para 0,55.
- Haan et al. (2017, Frontiers in Built Environment) estudam exatamente a contribuição da pressão estática e da duração nas pressões de pico em casa de duas águas em simulador de tornado [P, só título e estrutura].

---

## 5. Voo de detritos

### 5.1 Número de Tachikawa

$$K = \frac{\rho_{ar}\,U^2\,A}{2\,m\,g}$$

Razão entre força aerodinâmica e peso; principal parâmetro adimensional das trajetórias (nome proposto por Holmes, Baker & Tamura 2006) [P]. $K \approx 1$ corresponde ao início de movimento de detrito compacto solto [P — Kaye, Clemson]. Velocidade que dá $K=1$:

$$U_{K=1} = \sqrt{\frac{2\,m\,g}{\rho\,A}} = 4{,}04\sqrt{m/A}\quad(\rho = 1{,}2;\ m/A\ \text{em kg/m}^2)$$

### 5.2 Classificação de Wills, Lee & Wyatt (2002) e velocidade de início de voo

Três tipos: **compacto** (cubo/esfera, dimensão $\ell$), **placa/folha** (espessura $t$), **haste** (diâmetro $d$) [P — classificação]. Critério: força aerodinâmica ≥ $I$ × peso, onde $I$ é a "integridade da fixação" ($I = 1$ para objeto solto; $I > 1$ para objeto pregado/colado) e $C_F$ o coeficiente de força. Fórmulas [L, **não reconferidas no original**; a álgebra eu refiz [D]]:

$$\text{compacto:}\ \ U_f = \sqrt{\frac{2\,I\,\rho_m\,g\,\ell}{\rho_{ar}\,C_F}} \qquad \text{placa:}\ \ U_f = \sqrt{\frac{2\,I\,\rho_m\,g\,t}{\rho_{ar}\,C_F}} \qquad \text{haste:}\ \ U_f = \sqrt{\frac{\pi\,I\,\rho_m\,g\,d}{2\,\rho_{ar}\,C_F}}$$

Equivalente: voa quando $K\,C_F \ge I$. Consequência: para uma dada velocidade, só voam objetos **abaixo** de um tamanho/espessura; placas voam muito antes de compactos da mesma massa.

Exemplos [D], $\rho_{ar}=1{,}2$, $C_F = 1$, $I = 1$:

| Objeto | $\rho_m$ (kg/m³) | Dimensão | $U_f$ (m/s) |
|---|---|---|---|
| Brita de 20 mm | 2700 | $\ell$ = 0,02 m | 30 |
| Pedra de 100 mm | 2700 | $\ell$ = 0,10 m | 66 |
| Compensado de 12 mm | 600 | $t$ = 0,012 m | 11 |
| Telha de fibrocimento de 6 mm | 1600 | $t$ = 0,006 m | 12,5 |
| Telha cerâmica de 20 mm | 2000 | $t$ = 0,020 m | 26 |
| Tábua 2×4 deitada | 500 | $t$ = 0,038 m | 18 |
| Galho de 50 mm | 800 | $d$ = 0,05 m | 23 |

### 5.3 Tabela de detritos típicos

[D]/[E] para massas e áreas (dimensões nominais); 2×4 de teste [P].

| Objeto | $m$ (kg) | $A$ (m²) | $m/A$ (kg/m²) | $U_{K=1}$ (m/s) | $K$ a 50 m/s | $K$ a 90 m/s |
|---|---|---|---|---|---|---|
| Telha asfáltica (tira 1,0 × 0,33 m) | 1,1 | 0,33 | 3,4 | 7,5 | 45 | 146 |
| Chapa metálica ondulada 0,9 × 3 m, 0,5 mm | 12 | 2,7 | 4,5 | 8,6 | 34 | 110 |
| Compensado 1,22 × 2,44 m, 12 mm | 20 | 2,98 | 6,7 | 10,5 | 23 | 74 |
| **Tábua 2×4 do teste de míssil** (38 × 89 mm × 3,66 m) | **6,8** (15 lb) | 0,326 (de lado) | 20,9 | 18,5 | 7,3 | 23,7 |
| Tábua 2×4 de furacão | 4,1 (9 lb) | ~0,20 | 20,9 | 18,5 | 7,3 | 23,7 |
| Lixeira de 240 L vazia | 13 | 0,6 | 21,7 | 18,8 | 7,1 | 22,9 |
| Galho verde 2 m × 5 cm (sem folhas) | 3,1 | 0,10 | 31 | 22,6 | 4,9 | 15,9 |
| Telha cerâmica/concreto 0,42 × 0,33 m | 4,5 | 0,14 | 32 | 22,9 | 4,8 | 15,4 |
| Brita 20 mm | 0,011 | 0,00031 | 36 | 24,3 | 4,2 | 13,7 |
| Tijolo maciço | 2,3 | 0,022 | 104 | 41 | 1,5 | 4,8 |
| Pessoa de 80 kg | 80 | 0,7 | 114 | 43 | 1,3 | 4,3 |
| **Carro de 1500 kg** (em planta / de lado) | 1500 | 8,1 / 6,3 | 185 / 238 | 55 / 62 | 0,83 / 0,64 | 2,7 / 2,1 |
| Vaca de 600 kg | 600 | 1,6 | 375 | 78 | 0,41 | 1,3 |

O carro atinge $K \approx 1$ justamente na faixa de 55–62 m/s, coerente com o tombamento em túnel de vento (52–58 m/s) [P] de Schmidlin.

Padrões de ensaio de impacto [P — Texas Tech NWI, protocolos de 2015; FEMA P-361 / ICC 500]:

| Ensaio | Míssil | Velocidade |
|---|---|---|
| Abrigo de tornado (vento de projeto 250 mph = 112 m/s) | 2×4 de 15 lb (6,8 kg) | **100 mph (44,7 m/s) horizontal** = 0,40 × vento; **67 mph (30 m/s) vertical** = 2/3 da horizontal |
| ICC 500-2020, conforme zona de vento | idem | 80 a 100 mph |
| Abrigo de furacão | 2×4 de 9 lb (4,1 kg) | 0,40–0,50 × vento de projeto (horizontal); 0,10–0,33 × (vertical) |
| Envoltória, Código da Flórida | 2×4 de 9 lb | 34 mph (15,2 m/s) |

Energia do míssil de tornado: $\tfrac12\times6{,}8\times44{,}7^2 = 6{,}8$ kJ [D].

### 5.4 Equações de movimento

**Detrito compacto** (só arrasto; Holmes 2004; Baker 2007), forma dimensional:

$$m\,\frac{d\vec v}{dt} = \tfrac12\,\rho\,C_D\,A\,\lvert\vec V - \vec v\rvert\,(\vec V - \vec v) \;-\; m g\,\hat z$$

Forma adimensional ($\bar u = u/U$, $\bar w = w/U$, $\bar t = t g/U$, $\bar x = x g/U^2$) com vento horizontal uniforme $U$ [D, mesma forma de Baker 2007]:

$$\frac{d\bar u}{d\bar t} = K\,C_D\,(1-\bar u)\sqrt{(1-\bar u)^2 + \bar w^2} \qquad \frac{d\bar w}{d\bar t} = -K\,C_D\,\bar w\sqrt{(1-\bar u)^2 + \bar w^2} - 1$$

Solução analítica desprezando o movimento vertical [D, igual à de Holmes 2004]:

$$\frac{u}{U} = \frac{K C_D\,\bar t}{1 + K C_D\,\bar t} \qquad \bar x = \bar t - \frac{\ln(1 + K C_D\,\bar t)}{K C_D}$$

Tempo para chegar a metade do vento: $t_{1/2} = U/(g\,K\,C_D)$. Velocidade terminal de queda: $w_t = \sqrt{2mg/(\rho A C_D)} = U/\sqrt{K C_D}$.

**Placa** (2D, com rotação; Tachikawa 1983; Holmes, Letchford & Lin 2006; Baker 2007) [L para a forma; coeficientes na seção 2]:

$$m\,\dot u = \tfrac12\rho A V_r\left[C_D\,(U - u) - (C_L + C_{LA})\,(W - w)\right]$$

$$m\,\dot w = \tfrac12\rho A V_r\left[C_D\,(W - w) + (C_L + C_{LA})\,(U - u)\right] - m g$$

$$I_\theta\,\ddot\theta = \tfrac12\rho A\,\ell\,V_r^2\,(C_M + C_{MA}), \qquad V_r = \sqrt{(U-u)^2 + (W-w)^2},\quad I_\theta = \tfrac{1}{12} m\,\ell^2$$

- $C_D$, $C_L$ quase-estáticos em função do ângulo de ataque relativo $\alpha = \theta - \arctan[(W-w)/(U-u)]$; $C_M = C_N\,(x_{cp}/\ell)$.
- **Autorrotação / Magnus:** $C_{LA}$ e $C_{MA}$ dependem da razão de rotação $\bar\omega = \omega\,\ell/(2V_r)$. Modelo usado por Holmes et al. [L, **não confirmado**]: $C_{LA} \approx 0{,}42\,(\bar\omega/\bar\omega_0)$ para $\lvert\bar\omega\rvert \le \bar\omega_0$, saturando em ±0,42, com $\bar\omega_0 \approx 0{,}64$ (razão de rotação estável de placa quadrada); $C_{MA}$ amortece a rotação e a leva para $\bar\omega_0$: $C_{MA} \approx 0{,}12\,(1 - \bar\omega/\bar\omega_0)\,(\bar\omega/\bar\omega_0)$.
- Sinal do Magnus: placa girando com a borda de ataque subindo gera sustentação para cima; daí placas "planarem" centenas de metros.
- Em 3D (Richards et al. 2008) usa-se o mesmo esquema com 6 graus de liberdade e coeficientes medidos em túnel por ângulo de ataque e guinada.

**Versão barata para GPU [E]:** trate cada detrito como partícula com $K_{C_D}$ próprio e, para placas, some uma sustentação $C_L^{ef} = 0{,}3$–$0{,}4$ perpendicular a $\vec V_{rel}$ com direção sorteada e reorientada a cada 0,2–0,5 s (tombo aleatório). Reproduz a dispersão sem integrar a rotação.

### 5.5 Razão velocidade do detrito / velocidade do vento

Lin, Holmes & Letchford (2007): a razão depende sobretudo da **distância horizontal percorrida** [P, resumo]. Ajuste empírico [L, **coeficientes não reconferidos**]:

$$\frac{u}{U} \approx 1 - \exp\!\left(-\sqrt{2\,C\,K\,\bar x}\right), \qquad \bar x = \frac{g\,x}{U^2}, \qquad C \approx \begin{cases} 0{,}911 & \text{placas} \\ 0{,}809 & \text{compactos} \\ 0{,}801 & \text{hastes} \end{cases}$$

| Tipo | $u/U$ típico após 10–50 m | Origem |
|---|---|---|
| Placas (compensado, chapa, telha) | 0,5–0,9 | [L] |
| Compactos (pedra, tijolo) | 0,3–0,6 | [L] |
| Hastes (2×4) | 0,3–0,5 — a norma usa **0,40** (100 mph em 250 mph) | [P] para 0,40 |
| Componente vertical de impacto | 2/3 da horizontal (norma) | [P] |
| Carro arremessado | 0,1–0,3 | [E] |

Exemplo [D]: 2×4 de 6,8 kg a 100 m/s ($K = 29$), 20 m de voo → $\bar x = 0{,}0196$ → $u/U = 1 - e^{-\sqrt{2\times0{,}8\times29\times0{,}0196}} = 0{,}61$.

### 5.6 Detritos dentro do vórtice

- **Centrifugação** (Dowell et al. 2005 [L]): a partícula deriva para fora em relação ao ar com velocidade igual à terminal sob a "gravidade" centrípeta:

$$u_{r,rel} \approx w_t\sqrt{\frac{v_t^2/r}{g}}$$

  Ex. [D]: $v_t = 80$ m/s, $r = 100$ m → $a_c = 64\ \mathrm{m/s^2} = 6{,}5\,g$ → $u_{r,rel} = 2{,}55\,w_t$. Detritos pesados saem do núcleo rápido; poeira fica.
- **Sustentação pelo updraft**: o objeto sobe se $w_{ar} > w_t = \sqrt{2mg/(\rho A C_D)}$ (ver coluna $U_{K=1}$ da tabela 5.3, dividida por $\sqrt{C_D}$).
- Baker & Sterling (2017) [P, resumo]: o campo de vento do modelo deles foi usado para trajetórias; o comportamento é governado pelo Tachikawa baseado na velocidade de referência do tornado e pelo swirl ratio; detritos compactos são ejetados para fora e caem, os leves são capturados e sobem.

---

## 6. Decolagem de objeto apoiado no chão (atrito + sustentação)

Forças: arrasto $D = q\,C_D A_f$; sustentação $L = q\,C_L A_p$; peso $mg$; normal $N = mg - L$; atrito $\mu N$; mais a força de pressão do núcleo se o objeto for oco e selado.

$$\text{Desliza se}\quad q\,C_D A_f > \mu\,(m g - q\,C_L A_p) \;\Rightarrow\; U_{desl} = \sqrt{\frac{2\,\mu\,m\,g}{\rho\,(C_D A_f + \mu\,C_L A_p)}}$$

$$\text{Tomba se}\quad q\,(C_D A_f\,h_{cp} + C_L A_p\,x_L) > m g\,\frac{b}{2} \;\Rightarrow\; U_{tomba} = \sqrt{\frac{m\,g\,b}{\rho\,(C_D A_f\,h_{cp} + C_L A_p\,x_L)}}$$

$$\text{Decola se}\quad q\,C_L A_p > m g \;\Rightarrow\; U_{voa} = \sqrt{\frac{2\,m\,g}{\rho\,C_L A_p}}$$

$h_{cp}$ altura do centro de pressão; $b$ largura da base na direção do vento; $x_L \approx b/2$ braço da sustentação em relação à aresta de sotavento. Com fixação: troque $mg$ por $I\,mg$ (ou some a força de ancoragem). [D]

| Par de materiais | $\mu$ | Origem |
|---|---|---|
| Pneu / asfalto seco (deslizando de lado) | 0,7–0,9 | [L] |
| Pneu / asfalto molhado | 0,4–0,6 | [L] |
| Pneu / grama molhada | 0,2–0,35 | [L] |
| Madeira / concreto | 0,4–0,6 | [L] |
| Aço / concreto | 0,4–0,5 | [L] |
| Madeira ou plástico / grama, terra | 0,3–0,5 | [L] |

Sustentação de objeto colado ao chão [E]: placas/painéis deitados $C_L \approx 0{,}1$–$0{,}3$ (cresce muito se o vento entra por baixo de uma borda levantada → 1,0+); caixas $C_L \approx 0{,}2$–$0{,}4$; carro de lado $\approx 0{,}5$.

Exemplo carro 1500 kg (coeficientes da seção 2, $\mu = 0{,}7$) [D/E]: desliza a **43 m/s**, tomba a **50 m/s**, decola a **78 m/s**. Comparação com publicado: 39 m/s para deslizar carro de 1090 kg (Fujita 1979) [P]; 52–58 m/s para tombar (Schmidlin) [P]; arremesso em EF4, 74–89 m/s (Haan et al. 2017) [P].

Sequência recomendada no simulador [E]: (1) parado, com atrito estático; (2) desliza; (3) rola/tomba quando o momento vence; (4) vira partícula balística com $K$ da tabela 5.3 quando $L > mg$ **ou** quando o updraft local supera $w_t$.

---

## Fontes

Conferidas nesta pesquisa:

- Line, P., Coulbourne, W. (2018). *Technical aspects of ASCE 7-16: determining components and cladding roof design pressures*. Structure Magazine / American Wood Council. https://web-media.awc.org/wp-content/uploads/2021/12/17210645/C-CodeUpdates-Line-Jul18.pdf (também https://www.structuremag.org/article/technical-aspects-of-asce-7-16/)
- SPRI (2022). *ASCE 7* (apresentação com zonas de telhado plano do 7-16). https://www.spri.org/wp-content/uploads/2022/10/2022.2-ASCE-7.pdf
- Texas Tech University, National Wind Institute (2015). *Protocols for Debris Impact Testing*. https://www.depts.ttu.edu/nwi/research/DebrisImpact/downloads/ProtocolsforDebrisImpactTesting10222015.pdf
- FEMA (2023). *Recovery Advisory 1 — Essential Facilities* (velocidades de míssil do ICC 500-2020). https://www.fema.gov/sites/default/files/documents/fema_ra1-essential-facilities_022023.pdf
- Holmes, J. D., Baker, C. J., Tamura, Y. (2006). *Tachikawa number: a proposal*. JWEIA 94, 41–47. https://research.birmingham.ac.uk/en/publications/tachikawa-number-a-proposal/
- Kaye, N. B. (Clemson University). *Windborne debris hazards*. https://cecas.clemson.edu/~nbkaye/?p=136
- Lin, N., Holmes, J. D., Letchford, C. W. (2007). *Trajectories of wind-borne debris in horizontal winds and applications to impact testing*. J. Struct. Eng. 133(2), 274–282. https://collaborate.princeton.edu/en/publications/trajectories-of-wind-borne-debris-in-horizontal-winds-and-applica/ (resumo)
- Lewellen, D. C., Gong, B., Lewellen, W. S. (2008). *Effects of finescale debris on near-surface tornado dynamics*. J. Atmos. Sci. 65, 3247–3262. https://doi.org/10.1175/2008JAS2686.1 (resumo)
- Baker, C. J., Sterling, M. (2017). *Modelling wind fields and debris flight in tornadoes*. JWEIA 168. https://research.birmingham.ac.uk/en/publications/modelling-wind-fields-and-debris-flight-in-tornadoes/ (resumo)
- Lee, J. J., Samaras, T. M., Young, C. R. (2004). https://ams.confex.com/ams/pdfpapers/81700.pdf
- Blair, S. F. et al. (2008). https://ejssm.org/archives/wp-content/uploads/2021/09/vol3-3.pdf
- Schmidlin, T. et al. (2002). https://ams.confex.com/ams/pdfpapers/50675.pdf
- Haan, F. L. et al. (2017). *Critical wind speeds for tornado-induced vehicle movements*. https://research.birmingham.ac.uk/en/publications/critical-wind-speeds-for-tornado-induced-vehicle-movements/ (resumo)
- Haan, F. L. et al. (2017). *An examination of static pressure and duration effects on tornado-induced peak pressures on a low-rise building*. Frontiers in Built Environment 3:20. https://www.frontiersin.org/articles/10.3389/fbuil.2017.00020/pdf

Citadas de memória (não reconferidas; ver marcas [L]):

- Tachikawa, M. (1983). *Trajectories of flat plates in uniform flow with application to wind-generated missiles*. JWEIA 14, 443–453.
- Wills, J. A. B., Lee, B. E., Wyatt, T. A. (2002). *A model of wind-borne debris damage*. JWEIA 90, 555–565. https://doi.org/10.1016/S0167-6105(01)00197-0
- Holmes, J. D. (2004). *Trajectories of spheres in strong winds with application to wind-borne debris*. JWEIA 92, 9–22.
- Holmes, J. D., Letchford, C. W., Lin, N. (2006). *Investigations of plate-type windborne debris — Part II: computed trajectories*. JWEIA 94, 21–39.
- Baker, C. J. (2007). *The debris flight equations*. JWEIA 95, 329–353. https://doi.org/10.1016/j.jweia.2006.08.001
- Richards, P. J., Williams, N., Laing, B., McCarty, M., Pond, M. (2008). *Numerical calculation of the three-dimensional motion of wind-borne debris*. JWEIA 96, 2188–2202.
- Dowell, D. C., Alexander, C. R., Wurman, J. M., Wicker, L. J. (2005). *Centrifuging of hydrometeors and debris in tornadoes: radar-reflectivity patterns and wind-measurement errors*. Mon. Wea. Rev. 133, 1501–1524.
- Hoerner, S. F. (1965). *Fluid-Dynamic Drag*.
- ASCE/SEI 7-10, 7-16 (cap. 26–30) e 7-22 (cap. 32, cargas de tornado). https://www.asce.org/publications-and-news/asce-7
- FEMA P-361 (2021), *Safe Rooms for Tornadoes and Hurricanes*, 4ª ed. https://www.fema.gov/emergency-managers/risk-management/safe-rooms/resources
