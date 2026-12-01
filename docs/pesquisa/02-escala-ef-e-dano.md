# 02 — Escala Fujita Melhorada (EF) e limiares de dano

Pesquisa feita em 01/12/2026. Legenda: **[P]** publicado e conferido na fonte nesta pesquisa; **[L]** literatura citada de memória, não reconferida; **[D]** derivado por mim; **[E]** estimativa minha.

Conversão: 1 mph = 0,44704 m/s = 1,609 km/h. Todas as velocidades EF são **rajada de 3 s a 10 m de altura, exposição aberta**; são estimativas a partir de dano (elicitação de especialistas), não medições.

---

## 1. Faixas de vento da escala EF

[P — Texas Tech WISE/WSEC, *A Recommendation for an Enhanced Fujita Scale*, Tabela 6]

| Classe | Operacional (mph) | Operacional (m/s) | km/h | "Derivada" (mph) |
|---|---|---|---|---|
| EF0 | 65–85 | 29,1–38,0 | 105–137 | 65–85 |
| EF1 | 86–110 | 38,4–49,2 | 138–177 | 86–109 |
| EF2 | 111–135 | 49,6–60,4 | 179–217 | 110–137 |
| EF3 | 136–165 | 60,8–73,8 | 219–266 | 138–167 |
| EF4 | 166–200 | 74,2–89,4 | 267–322 | 168–199 |
| EF5 | > 200 | > 89,4 | > 322 | 200–234 |

Código: `ef = 0 se v<38.2; 1 se v<49.4; 2 se v<60.6; 3 se v<74.0; 4 se v<89.4; senão 5` (v em m/s; abaixo de 29 m/s = sem classificação).

Radar móvel indica que o vento real costuma estar 1,2–1,5 categoria (~20 m/s) acima do que o dano sugere [P — Wurman et al. 2021].

---

## 2. Indicadores de Dano (DI) relevantes para um vilarejo

A escala tem 28 DIs [P]. Relevantes: 1 SBO, 2 FR12, 3 MHSW, 4 MHDW, 24 ETL, 26 FSP, 27 TH, 28 TS. Colunas: EXP = esperado, LB = limite inferior, UB = limite superior.

**Como usar no jogo [E]:** para cada objeto sorteie um limiar por DOD numa distribuição triangular (LB, EXP, UB) ou normal com $\sigma \approx (UB - LB)/4$; construção fraca → perto de LB; reforçada → perto de UB.

### 2.1 FR12 — Residência de 1 ou 2 famílias (DI 2)

[P — Texas Tech, Tabela 4; valores idênticos aos da versão canadense em km/h]. Construção típica: estrutura de madeira, telhado de telha asfáltica/cerâmica/metal sobre compensado ou OSB, treliças pré-fabricadas, garagem anexa.

| DOD | Dano | EXP mph | LB mph | UB mph | EXP m/s | LB m/s | UB m/s | EF (EXP) |
|---|---|---|---|---|---|---|---|---|
| 1 | Limiar de dano visível | 65 | 53 | 80 | 29,1 | 23,7 | 35,8 | EF0 |
| 2 | Perda de cobertura do telhado (< 20%), calhas, toldos; perda de revestimento vinílico/metálico | 79 | 63 | 97 | 35,3 | 28,2 | 43,4 | EF0 |
| 3 | Vidros de portas e janelas quebrados | 96 | 79 | 114 | 42,9 | 35,3 | 51,0 | EF1 |
| 4 | Levantamento do deck do telhado, perda de > 20% da cobertura; chaminé cai; portão da garagem colapsa; varanda/garagem aberta falha | 97 | 81 | 116 | 43,4 | 36,2 | 51,9 | EF1 |
| 5 | Casa inteira desloca-se da fundação | 121 | 103 | 141 | 54,1 | 46,0 | 63,0 | EF2 |
| 6 | Grandes seções da estrutura do telhado removidas; maioria das paredes de pé | 122 | 104 | 142 | 54,5 | 46,5 | 63,5 | EF2 |
| 7 | Paredes externas colapsam | 132 | 113 | 153 | 59,0 | 50,5 | 68,4 | EF2 |
| 8 | Maioria das paredes colapsa, exceto pequenos cômodos internos | 152 | 127 | 178 | 67,9 | 56,8 | 79,6 | EF3 |
| 9 | Todas as paredes colapsam | 170 | 142 | 198 | 76,0 | 63,5 | 88,5 | EF4 |
| 10 | Destruição de residência bem construída; laje varrida | 200 | 165 | 220 | 89,4 | 73,8 | 98,3 | EF5 |

Notas da versão canadense [P]: casa **não ancorada** → use o LB do DOD 5 (46 m/s); **telhado de quatro águas** → puxe DOD 4 e DOD 6 para o UB.

### 2.2 Casa móvel de largura simples — MHSW (DI 3)

[P]. Chassi de aço sobre pilaretes de bloco, cintas e âncoras no solo.

| DOD | Dano | EXP mph | LB | UB | EXP m/s | LB m/s | UB m/s |
|---|---|---|---|---|---|---|---|
| 1 | Limiar de dano visível | 61 | 51 | 76 | 27,3 | 22,8 | 34,0 |
| 2 | Perda de telhas ou levantamento parcial da cobertura metálica | 74 | 61 | 92 | 33,1 | 27,3 | 41,1 |
| 3 | Unidade desliza dos pilaretes, permanece em pé | 87 | 72 | 103 | 38,9 | 32,2 | 46,0 |
| 4 | Telhado arrancado por completo; maioria das paredes de pé | 89 | 73 | 112 | 39,8 | 32,6 | 50,1 |
| 5 | Unidade tomba de lado ou de cabeça para baixo, essencialmente intacta | 98 | 84 | 114 | 43,8 | 37,6 | 51,0 |
| 6 | Telhado e paredes destruídos; piso e chassi ficam no lugar | 105 | 87 | 123 | 46,9 | 38,9 | 55,0 |
| 7 | Unidade rola ou é lançada; telhado e paredes separam-se do piso | 109 | 96 | 128 | 48,7 | 42,9 | 57,2 |
| 8 | Chassi separa-se, rola, tomba e fica retorcido | 118 | 101 | 136 | 52,8 | 45,2 | 60,8 |
| 9 | Destruição completa; destroços levados pelo vento | 127 | 110 | 148 | 56,8 | 49,2 | 66,2 |

### 2.3 Casa móvel de largura dupla — MHDW (DI 4)

[P]

| DOD | Dano | EXP mph | LB | UB | EXP m/s |
|---|---|---|---|---|---|
| 1 | Limiar de dano visível | 61 | 51 | 76 | 27,3 |
| 2 | Perda de telhas/cobertura (< 20%) | 76 | 62 | 88 | 34,0 |
| 3 | Varandas ou garagens abertas danificadas | 78 | 67 | 96 | 34,9 |
| 4 | Janelas quebradas | 83 | 68 | 95 | 37,1 |
| 5 | Levantamento do deck e perda de > 20% da cobertura | 88 | 75 | 108 | 39,3 |
| 6 | Telhado arrancado por completo; maioria das paredes de pé | 93 | 77 | 110 | 41,6 |
| 7 | Unidade desliza dos pilaretes | 94 | 78 | 109 | 42,0 |
| 8 | Remoção de toda a estrutura do telhado; maioria das paredes de pé | 97 | 80 | 117 | 43,4 |
| 9 | Destruição de telhado e paredes; chassi no lugar | 113 | 93 | 131 | 50,5 |
| 10 | Unidade rola, desloca-se ou é lançada | 114 | 82 | 130 | 51,0 |
| 11 | Chassi separa-se do piso, rola e tomba, retorcido | 127 | 109 | 145 | 56,8 |
| 12 | Destruição completa; destroços levados | 134 | 119 | 154 | 59,9 |

### 2.4 Pequenos celeiros e galpões rurais — SBO (DI 1)

[P]. Menos de 230 m², pilares e vigas de madeira ou metal, portas grandes.

| DOD | Dano | EXP mph | LB | UB | EXP m/s |
|---|---|---|---|---|---|
| 1 | Limiar de dano visível | 62 | 53 | 78 | 27,7 |
| 2 | Perda de painéis de telhado (madeira/metal) | 74 | 61 | 91 | 33,1 |
| 3 | Colapso das portas | 83 | 68 | 102 | 37,1 |
| 4 | Grande perda de painéis do telhado | 90 | 78 | 110 | 40,2 |
| 5 | Levantamento ou colapso da estrutura do telhado | 93 | 77 | 114 | 41,6 |
| 6 | Colapso das paredes | 97 | 81 | 119 | 43,4 |
| 7 | Tombamento ou deslizamento da estrutura inteira | 99 | 83 | 118 | 44,3 |
| 8 | Destruição total | 112 | 94 | 131 | 50,1 |

### 2.5 Árvores de madeira dura — TH (DI 27) e de madeira mole — TS (DI 28)

Dura: carvalho, bordo, bétula, freixo. Mole: pinheiro, abeto, cedro, cipreste.

| DOD | Dano | TH EXP/LB/UB (mph) | TH EXP (m/s) | TS EXP/LB/UB (mph) | TS EXP (m/s) |
|---|---|---|---|---|---|
| 1 | Galhos pequenos quebrados (até 2,5 cm) | 60 / 48 / 72 | 26,8 | 60 / 48 / 72 | 26,8 |
| 2 | Galhos grandes quebrados (2,5–7,5 cm) | 74 / 61 / 88 | 33,1 | 75 / 62 / 88 | 33,5 |
| 3 | Árvores desenraizadas | 94 (ou 91) / 76 / 118 | 42,0 (40,7) | 87 / 73 / 113 | 38,9 |
| 4 | Troncos partidos | 107 (ou 110) / 93 / 134 | 47,8 (49,2) | 104 / 88 / 128 | 46,5 |
| 5 | Árvores descascadas, só tocos dos galhos maiores | 143 / 123 / 167 | 63,9 | 131 / 112 / 153 | 58,6 |

[P]. **Divergência:** no relatório do Texas Tech que extraí, a tabela principal de TH traz EXP = 94 e 107 mph nos DOD 3 e 4, mas o apêndice de elicitação do mesmo relatório mostra médias 91 e 110 mph (que são os valores que lembro das páginas do NWS [L]). A diferença é de ~1,5 m/s; use 91/110.

### 2.6 Linhas de transmissão/distribuição — ETL (DI 24) e postes de luz — FSP (DI 26)

[P]

| DI | DOD | Dano | EXP mph | LB | UB | EXP m/s |
|---|---|---|---|---|---|---|
| ETL | 1 | Limiar de dano visível | 83 | 70 | 98 | 37,1 |
| ETL | 2 | Cruzeta de madeira quebrada | 99 | 80 | 114 | 44,3 |
| ETL | 3 | Postes de madeira inclinados | 108 | 85 | 130 | 48,3 |
| ETL | 4 | **Postes de madeira quebrados** | 118 | 98 | 142 | 52,8 |
| ETL | 5 | Postes de aço ou concreto quebrados/dobrados | 138 | 115 | 149 | 61,7 |
| ETL | 6 | Torres treliçadas metálicas colapsam | 141 | 116 | 165 | 63,0 |
| FSP | 1 | Limiar de dano visível | 81 | 67 | 100 | 36,2 |
| FSP | 2 | Poste dobrado | 102 | 85 | 120 | 45,6 |
| FSP | 3 | Poste colapsado | 118 | 99 | 138 | 52,8 |

A extração do PDF do ETL veio desalinhada; reordenei as colunas (os valores EXP 83/99/108/118/138/141 batem com os que conheço da lista do NWS).

---

## 3. "Em que vento acontece o quê" — resumo para o vilarejo

| Evento | Vento esperado (m/s) | Faixa (m/s) | Base |
|---|---|---|---|
| Galhos pequenos quebram | 27 | 21–32 | [P] TH/TS DOD 1 |
| **Telhas começam a sair** (< 20%) | 35 | 28–43 | [P] FR12 DOD 2 |
| Galhos grandes quebram | 33 | 27–39 | [P] |
| **Cerca de madeira cai** | 30–36 | 25–38 | [E] ver seção 6 |
| Casa móvel desliza dos apoios | 39 | 32–46 | [P] MHSW DOD 3 |
| Carro começa a deslizar (asfalto) | 39–45 | — | [P] Fujita 1979 (39 m/s, carro de 1090 kg); [D] seção 4 |
| Árvores desenraizam | 39–42 | 33–53 | [P] |
| Janelas quebram | 43 | 35–51 | [P] FR12 DOD 3 |
| **Deck do telhado levanta**, portão de garagem cede | 43 | 36–52 | [P] FR12 DOD 4 |
| Casa móvel tomba | 44 | 38–51 | [P] MHSW DOD 5 |
| Troncos partem | 46–49 | 39–60 | [P]; Virot et al.: ~42 m/s [P] |
| Poste de madeira quebra | 53 | 44–63 | [P] ETL DOD 4 |
| **Carro tomba** (primeiros casos) | 52–58 | 52–81 | [P] Schmidlin et al., vento a 1 m sobre o veículo |
| Casa sai da fundação | 54 | 46–63 | [P] FR12 DOD 5 |
| **Telhado inteiro sai** | 54,5 | 46,5–63,5 | [P] FR12 DOD 6 |
| Casa móvel totalmente destruída | 57 | 49–66 | [P] |
| **Paredes externas caem** | 59 | 50–68 | [P] FR12 DOD 7 |
| Árvores descascadas | 59–64 | 50–75 | [P] |
| Só cômodos internos de pé | 68 | 57–80 | [P] FR12 DOD 8 |
| **Todas as paredes caem** | 76 | 63–89 | [P] FR12 DOD 9 |
| **Carro é arremessado (lofting)** | ~75–90 | — | [P] Haan et al. 2017 (faixa EF4, sem valor exato); [D] 78 m/s na seção 4 |
| **Casa varrida da fundação** | 89 | 74–98 | [P] FR12 DOD 10 |

---

## 4. Veículos

### 4.1 Dados publicados

**Schmidlin et al. (2002)** — túnel de vento, modelos em escala 1/6 de sedã médio e minivan, inclinados 5° a sotavento para simular rolagem da suspensão; "upset" = primeiro pneu sem carga; vento a ~1 m de altura sobre o veículo [P]:

| Veículo | Direção mais vulnerável | Vento de tombamento | Outros ângulos |
|---|---|---|---|
| Sedã | 140° (traseira-lateral) | **52 m/s (115 mph)** | 58–67 m/s (130–150 mph) |
| Minivan | 50° e 140° | **58 m/s (130 mph)** | 72–81 m/s (160–180 mph) |

- Abaixo de 52 m/s sobre o veículo o tombamento é improvável; acima de ~81 m/s a maioria tomba. [P]
- Equivalente a 10 m com perfil logarítmico ($z_0 = 0{,}01$ m): 75–120 m/s. [P]
- Veículos instrumentados que **não** se moveram: 44 m/s (média de 6 s a 3 m) e rajada de 47 m/s. [P]

**Estudo de campo de Schmidlin** (291 veículos estacionados a ≤ 10 m de casas atingidas, 9 tornados, 1994–1999) [P]:

| Dano na casa | n | Não se moveram | Não tombaram |
|---|---|---|---|
| F1–F2 | 165 | 72% | 96% |
| F3–F4 | 126 | 50% | 82% |

**Paulikas, Schmidlin & Marshall (2016)** — 959 veículos, 12 eventos [P, resumo]:

| Classe | Deslocados (qualquer movimento) | Rolados ou arremessados |
|---|---|---|
| EF0 | ~10% | ~0% |
| EF1–EF2 | ~36% | ~5% |
| EF3–EF4 | ~63% | ~15% |
| EF5 | 100% | — |

**Haan, Sarkar, Kopp & Stedman (2017)** — simulador de tornado e túnel de camada limite [P, resumo; **não obtive os valores exatos em m/s**]: deslizamento previsto em velocidades EF1 (38–49 m/s) e arremesso (minivan) no início da faixa EF4 (~74–80 m/s). São velocidades de início em terreno aberto; no campo só 24% deslizam em EF1 e 15% tombam/voam em EF4, por causa do abrigo de casas e árvores.

**Outros valores citados em Schmidlin et al. (2002)** [P]:

| Fonte | Objeto | Vento |
|---|---|---|
| Fujita (1979) | Deslizar carro de 1090 kg | 39 m/s a 5 m |
| Fujita (1979) | Chalés e casas móveis não ancorados deslizam | 32 m/s |
| Grazulis (1993) | "Estado sem peso" de carro de 1820 kg | 51 m/s |
| Grazulis (1993) | Idem, casa móvel de 17.800 kg | 39 m/s |
| Saiidi & Maragakis (1995) | Tombar trailer de viagem de 5,5 m | 24 m/s |
| Saiidi & Maragakis (1995) | Tombar motor-home de 9 m | 29 m/s |
| Saiidi & Maragakis (1995) | Tombar carreta de 13.600 kg | 33 m/s |
| Saiidi & Maragakis (1995) | Tombar van-camper de 5 m | 45 m/s |
| Idem (calculado por Schmidlin) | Tombar minivan | 53 m/s |
| Wolde-Tinsae et al. (1985) | Levantar caminhão de 5443 kg (deslocado 100 m) | 80 m/s (credibilidade "questionável") |

Sugestão de Schmidlin para descrições de dano [P]: ~43 m/s: caminhões altos, trailers e ônibus podem tombar; ~56 m/s: carros podem ser movidos, < 10% tombam; ~70 m/s: 10–50% tombam, podem ser rolados/arremessados; ~90 m/s: > 50% tombam.

### 4.2 Modelo simples calibrado [E/D]

Carro de 1500 kg, vento de lado: área lateral $A_s = 6{,}3\ \mathrm{m^2}$, área em planta $A_p = 8{,}1\ \mathrm{m^2}$, $C_D = 1{,}0$ (sobre $A_s$), $C_L = 0{,}5$ (sobre $A_p$), bitola $b = 1{,}55$ m, altura do centro de pressão $h = 0{,}7$ m, atrito lateral $\mu = 0{,}7$, $\rho = 1{,}2$. Os coeficientes são **estimativas minhas**, escolhidas para reproduzir os dados acima.

$$U_{desliza} = \sqrt{\frac{2\mu m g}{\rho\,(C_D A_s + \mu C_L A_p)}} = 43\ \mathrm{m/s} \qquad U_{tomba} = \sqrt{\frac{m g\,b}{\rho\,(C_D A_s h + C_L A_p\,b/2)}} = 50\ \mathrm{m/s} \qquad U_{voa} = \sqrt{\frac{2 m g}{\rho\,C_L A_p}} = 78\ \mathrm{m/s}$$

Comparação: Fujita 39 m/s para 1090 kg → escala $\sqrt{1500/1090}$ = 46 m/s; Schmidlin 52 m/s; Haan "início de EF4" ≈ 74–80 m/s. Todos os limiares escalam com $\sqrt{m}$.

Probabilidade para o jogo [E], ajustada aos percentuais de Paulikas: `p_move = smoothstep(30, 75, v)`, `p_tomba = smoothstep(50, 95, v)` com v = vento local em m/s a 1 m.

---

## 5. Árvores: quebra e desenraizamento (HWIND / ForestGALES)

Momento resistente crítico [P — vinheta do pacote `fgr` (ForestGALES)]:

$$M_{quebra} = \frac{\pi}{32}\,f_{nó}\;\mathrm{MOR}\;d^3 \qquad\qquad M_{tomba} = C_{reg}\cdot SW$$

- $d$ = diâmetro à altura do peito (1,3–1,4 m), em m; MOR = módulo de ruptura da madeira verde (Pa); $f_{nó}\in(0,1]$ fator de nós.
- $SW$ = massa do fuste (kg); $C_{reg}$ (N·m/kg) depende de espécie, solo e profundidade de raiz (rasa < 80 cm; profunda > 80 cm).
- A árvore falha pelo **menor** dos dois ventos críticos. [P]

Momento aplicado na base (forma HWIND) [L]:

$$M_{vento} = \tfrac12\,\rho\,C_d\,A_{copa}(U)\,U^2\,h_{cp}\cdot f_{raj}\cdot f_{peso} \qquad\Rightarrow\qquad U_{crit} = \sqrt{\frac{2\,M_{crit}}{\rho\,C_d\,A_{copa}\,h_{cp}\,f_{raj}\,f_{peso}}}$$

| Parâmetro | Valor | Origem |
|---|---|---|
| MOR padrão no HWIND | 53,6 MPa | [P] página arquivada do HWIND (via resumo de busca) |
| MOR madeira verde, coníferas | 30–45 MPa | [L] |
| MOR madeira verde, folhosas | 45–70 MPa | [L] |
| $f_{nó}$ | 0,8–1,0 | [L] |
| $C_d$ da copa (com perfilamento ao vento) | 0,29 padrão no HWIND; 0,2–0,4 | [P] / [L] |
| Redução da área da copa com o vento | até ~20% da área em repouso acima de 20 m/s (HWIND) | [L] |
| $f_{peso}$ (momento extra do peso da copa deslocada) | 1,1–1,3 | [L] |
| $f_{raj}$ (pico/média) | 1,5–2,5 em povoamento; 1,0 se $U$ já for rajada | [L] |
| $C_{reg}$ | 110–180 N·m/kg | [L] **não confirmado** |

**Virot et al. (2016, Phys. Rev. E)** [P, via Physics World]: troncos quebram a **~42 m/s (≈ 150 km/h)** quase independentemente de tamanho e espécie; dobrar a altura aumenta a velocidade crítica em só 9%. Lei de escala $U_c \propto D^{0{,}75}/L$ [L].

Exemplo [D/E]: $d = 0{,}30$ m, MOR = 40 MPa, $f_{nó}=0{,}85$ → $M_{quebra} = 90$ kN·m. Copa de 30 m², $C_d = 0{,}3$, $h_{cp}=10$ m, $f=1$ → $U_{crit} = \sqrt{2\times 90100/(1{,}2\times0{,}3\times30\times10)} = 41$ m/s (coerente com Virot e com EF TH/TS DOD 4).

Regra para o jogo [E]: solo encharcado ou raiz rasa → desenraiza a 0,8× o vento de quebra; solo firme → o tronco parte primeiro. Árvores sem folhas (inverno): área da copa ×0,4.

---

## 6. Cercas de madeira

A escala EF americana **não tem DI para cercas**; não encontrei valor publicado específico. Estimativa de engenharia [E/D]:

Painel cego de 1,8 m de altura, postes 4×4 (89×89 mm) a cada 2,4 m, coeficiente de força de muro isolado $C_f \approx 1{,}3$ [L, ASCE 7 para muros/placas sólidas], MOR efetivo do poste 30–40 MPa:

$$M_{cap} = \mathrm{MOR}\cdot\frac{b^3}{6} = 3{,}5\text{–}4{,}7\ \mathrm{kN\,m} \qquad M_{vento} = q\,C_f\,(1{,}8\times2{,}4)\times0{,}9 \qquad\Rightarrow\qquad U_{falha} = 34\text{–}39\ \mathrm{m/s}$$

| Condição | Vento de falha (m/s) |
|---|---|
| Postes apodrecidos ou sapata rasa | 22–28 |
| Cerca cega em bom estado | 30–38 |
| Cerca vazada (50% de abertura; carga ÷ 2) | 43–54 |
| Alambrado (tela) | > 55, salvo impacto de detritos |

---

## 7. Checagem física do telhado (liga este arquivo ao 03)

Sucção líquida numa zona: $p = q\,(GC_p - GC_{pi})$ com $q = \tfrac12\rho V^2$.

| Evento | Vento (m/s) | $q$ (Pa) | Zona e coeficiente | Sucção (kPa) | Resistência típica |
|---|---|---|---|---|---|
| Telhas saem | 35 | 735 | canto/beiral, $-2{,}6 - 0{,}18$ | 2,0 | Telha asfáltica colada/pregada: ~1,5–3 kPa [E] |
| Deck levanta | 43 | 1110 | canto, $-2{,}6 - 0{,}55$ (janela quebrada) | 3,5 | Compensado pregado a cada 30 cm: ~2,5–4,5 kPa [E] |
| Telhado inteiro sai | 54,5 | 1782 | média do telhado, $-0{,}9 - 0{,}55$ | 2,6 | Peso próprio 0,5–0,7 kPa + ligação treliça-parede pregada em ângulo ~1–2 kPa [E] |

[D] para as pressões; resistências são estimativas e variam muito com a construção.

---

## Fontes

Conferidas nesta pesquisa:

- McDonald, J. R., Mehta, K. C. et al. (2004/2006). *A Recommendation for an Enhanced Fujita Scale (EF-Scale)*. Wind Science and Engineering Center, Texas Tech University. https://www.depts.ttu.edu/nwi/pubs/fscale/efscale.pdf
- Environment and Climate Change Canada. *Enhanced Fujita scale damage indicators and degrees of damage — FR12*. https://www.canada.ca/en/environment-climate-change/services/seasonal-weather-hazards/publications/enhanced-fujita-scale-damage-indicators/chapter-2.html
- NWS Norman. *The Enhanced Fujita Scale*. https://www.weather.gov/oun/efscale
- NOAA Storm Prediction Center. *Enhanced F Scale for Tornado Damage*. https://www.spc.noaa.gov/efscale/
- Schmidlin, T., Hammer, B., King, P., Ono, Y., Miller, L. S., Thumann, G. (2002). *Wind speeds required to upset vehicles*. AMS, paper 2.2 (versão de conferência de "Unsafe at any (wind) speed?", BAMS 83, 1821–1830). https://ams.confex.com/ams/pdfpapers/50675.pdf
- Paulikas, M. J., Schmidlin, T. W., Marshall, T. P. (2016). *The stability of passenger vehicles at tornado wind intensities of the (Enhanced) Fujita scale*. Weather, Climate, and Society 8. https://doi.org/10.1175/WCAS-D-15-0051.1 (resumo)
- Haan, F. L., Sarkar, P. P., Kopp, G. A., Stedman, D. A. (2017). *Critical wind speeds for tornado-induced vehicle movements*. JWEIA 168, 1–8. https://research.birmingham.ac.uk/en/publications/critical-wind-speeds-for-tornado-induced-vehicle-movements/ (resumo)
- Locatelli, T. et al. *fgr — ForestGALES em R: Critical Resistive Moments*. https://rdrr.io/github/tom-locatelli/fgr/f/vignettes/Critical_Resistive_Moments.Rmd
- Peltola, H. *HWIND* (descrição arquivada). https://macaulay.webarchive.hutton.ac.uk/storms/private/meta_results/mod_ok/hwind_jo.html
- Physics World (2016). *Trees break at fixed wind speed, irrespective of size or species* (sobre Virot et al., Phys. Rev. E 93, 023001). https://physicsworld.com/a/trees-break-at-fixed-wind-speed-irrespective-of-size-or-species/
- Wurman, J. et al. (2021). PNAS 118. https://ui.adsabs.harvard.edu/abs/2021PNAS..11821535W

Citadas de memória (não reconferidas):

- Peltola, H., Kellomäki, S., Väisänen, H., Ikonen, V.-P. (1999). *A mechanistic model for assessing the risk of wind and snow damage...* Can. J. For. Res. 29, 647–661.
- Gardiner, B., Peltola, H., Kellomäki, S. (2000). *Comparison of two models for predicting the critical wind speeds required to damage coniferous trees*. Ecological Modelling 129, 1–23.
- ASCE/SEI 7-16, cap. 29 (muros e placas sólidas isoladas). https://www.asce.org/publications-and-news/asce-7
