# 07 — Referências visuais: como é um tornado e um furacão de verdade (guia de arte para o shader)

> Pesquisa feita em 02/12/2026. Objetivo: dar a quem vai reescrever `volume_march.comp`, `dens_sources.comp` e a camada de nuvem um alvo visual **mensurável**, tirado de fotos, guias de observadores e *breakdowns* de VFX.
>
> **Como ler as marcas de procedência** (estão em todo o texto):
>
> - **[V]** = *vi a imagem* nesta pesquisa (aberta no navegador e descrita por mim). São 17 fotos, listadas no §0.
> - **[L]** = *li* na fonte citada (texto, legenda ou resumo da página).
> - **[C]** = conhecimento prévio meu, **não reconferido** nesta pesquisa (a fonte não abriu ou não foi buscada). Tratar como hipótese boa, não como fato.
> - **[I]** = interpretação, conta ou estimativa minha a partir do que foi visto ou lido.
>
> Não vi nenhum vídeo. Tudo o que é movimento (§4) vem de texto, de contas com o modelo do vórtice ou de [C].
> Cores e luminâncias são **estimativas a olho sobre JPEGs já revelados pela câmera** (display-referred), não medidas radiométricas. Servem para acertar *razões* entre elementos, não valores absolutos.

## 0. O que foi visto (as 17 fotos) e o que cada uma ensina

Todas no Wikimedia Commons; abrir com `https://commons.wikimedia.org/wiki/File:<nome>`.

| # | Arquivo | O que mostra [V] | Lição para o shader [I] |
|---|---|---|---|
| 1 | `Waurika_Oklahoma_Tornado_Back_and_Front.jpg` | O **mesmo tornado**, 30/05/1976, por dois fotógrafos quase ao mesmo tempo. Com o sol nas costas: cone cinza-azulado claro, só um pouco mais claro que o céu verde-petróleo atrás (contraste baixo). Contra a luz: cone **preto**, base da nuvem quase preta, chão preto, e uma **faixa creme-amarelada brilhante** no horizonte, riscada por cortinas verticais de chuva | O funil não tem "cor própria". A aparência é função do ângulo sol–funil–câmera. A faixa clara sob a base é o elemento mais brilhante do quadro |
| 2 | `F5_tornado_Elie_Manitoba_2007.jpg` | Cone/tromba **liso**, branco-acinzentado, eixo levemente curvo; alarga de forma contínua até virar um colarinho que se funde na base; nuvem de detritos oliva-acastanhada, translúcida, 4 a 5 vezes mais larga que o funil no chão e baixa (~10% da altura); base ardósia com textura de "couve-flor invertida"; horizonte estourado em creme; um fiapo de scud pendurado ao lado do colarinho | Funil laminar bem iluminado: sombreamento suave de cilindro (um lado ~2× mais claro), sem estrias. A transição funil → base é uma **curva**, não um degrau |
| 3 | `Wall_cloud12_-_NOAA.jpg` | Nuvem-parede escura com a borda inferior **esfarrapada**, fiapos pendentes; à esquerda a **fenda clara** (clear slot) curva entrando por trás; cortina de chuva tênue na zona clara | A borda de baixo da nuvem-parede é o lugar da erosão por ruído. A fenda clara é um recorte curvo de céu brilhante colado na parede |
| 4 | `Alfalfa_Tornado_-_NOAA.jpg` | Nuvem-parede em blocos, rebaixada cerca de 1/3 da distância base–chão, com um cone pequeno saindo do ponto mais baixo; fenda clara creme muito brilhante à esquerda; o flanco da nuvem-parede voltado para a fenda é cinza-azulado mais claro | O funil nasce **da nuvem-parede**, não da laje. A fenda clara ilumina de lado a nuvem-parede |
| 5 | `Supercell_thunderstorm_over_Needmore,_Texas._May_4,_2019.jpg` | Estrutura em **camadas lisas empilhadas** (estrias), tom verde-água no interior, scud/nuvem-parede alaranjados pelo sol baixo, base livre de chuva em primeiro plano, chuva como véu claro ao fundo | "Nave-mãe": faixas horizontais laminares em volta do mesociclone; cor quente embaixo, fria em cima ao pôr do sol |
| 6 | `Wall_Cloud_in_NE_Colorado.jpg` | Nuvem-parede com **nuvem de cauda**: faixa horizontal longa e chata, borda inferior irregular, cinza-acastanhado muito escuro contra a faixa clara de baixo | Cauda = lâmina baixa, 5 a 10 vezes mais comprida que alta, apontando para a chuva |
| 7 | `Stovepipe_Tornado_near_Yuma,_Colorado.jpg` | Tubo cinza quase do mesmo tom da chuva/névoa de trás (o funil é até um pouco **mais escuro** que o fundo), bordas moles, metade de baixo se dissolvendo em névoa; nuvem-parede bojuda à esquerda | A maioria dos tornados reais é de **baixo contraste**. Funil nítido e branco é exceção fotogênica |
| 8 | `Rope_tornado_in_LaGrange,_Wyoming.jpg` | Corda branca em "S", largura ~1/60 do comprimento, com trecho quase horizontal no alto; borda levemente trançada; mais clara que o fundo cinza-azulado | Fase de dissipação: eixo curvo em 3D, espessura quase constante |
| 9 | `2024-04-26-Elkhorn-NE.jpg` | Cunha: bloco ardósia tão largo quanto alto, **quase indistinguível da base**; só uma fresta clara no horizonte à esquerda denuncia o contorno | Cunha = "a nuvem encostou no chão". Sem borda nítida; lê-se pela silhueta contra a fresta clara |
| 10 | `A_tornado_near_Anadarko,_Oklahoma,_on_May_3,_1999.jpg` | Cone inclinado, liso, cinza-médio mais claro que a base; nuvem de poeira escura e translúcida na base, ~3× a largura do funil no chão; base esfarrapada com scud; cúmulos claros ao fundo | Inclinação do eixo de 15 a 25° é normal mesmo em tornado maduro |
| 11 | `1957_Dallas_multi-vortex_1_edited.JPG` | Rebaixamento largo em tigela (nuvem-parede) que afunila em **vários filetes** finos no chão; fundo estourado | Multivórtice: os subvórtices aparecem como filetes abaixo de um bojo comum |
| 12 | `Dimmitt_Tornado1_-_NOAA.jpg` | De perto, contra a luz: coluna **preta**, bainha de poeira oliva-marrom translúcida em volta, nuvem de detritos mais larga na base, céu amarelo-esverdeado, nuvens verde-petróleo | De perto o funil ocupa o quadro e a borda é mole; a bainha de poeira tem cor do solo e é mais clara que o núcleo |
| 13 | `Chaparral_Supercell_2.JPG` | Supercélula a dezenas de km: bigorna e torre branco-douradas, base escura | Só serve para o fundo distante; não é a vista do vilarejo |
| 14 | `Rolling-thunder-cloud.jpg` | Nuvem-prateleira: arcos lisos em camadas na frente, e por baixo um **verde-petróleo escuro turbulento** | Prateleira = laminar por cima, caótico por baixo |
| 15 | `Hurricane_Katrina_Eye_viewed_from_Hurricane_Hunter.jpg` | Parede do olho vista de avião: paredão branco inclinado, céu azul-cobalto em cima, estratocúmulos no fundo | Efeito estádio; iluminação de nuvem branca espessa sob sol alto |
| 16 | `May_20,_2013_Moore,_Oklahoma_tornado.JPG` | Cunha/cone largo ardósia saindo de uma base ardósia; à esquerda um **véu de chuva claro**, leitoso; campo verde vivo e estrada iluminados em primeiro plano | O chão perto da câmera pode estar em luz enquanto o tornado está em sombra; a chuva é mais clara que a nuvem |
| 17 | `Binger_Oklahoma_Tornado.jpg` | Cunha marrom-arroxeada muito escura, larga como o quadro, com duas frestas brancas nos cantos | Cunha violenta: massa escura, com cor de poeira, sem detalhe interno |

Não abri: fotos de El Reno 2013, Tuscaloosa 2011, Campo 2010, Rozel 2013, Dodge City 2016 (a busca no Commons não devolveu e as páginas dos caçadores vieram sem texto). O que digo delas é [L] ou [C].

## 1. Anatomia de uma supercélula tornádica vista do chão

Posições no hemisfério norte, tempestade andando para nordeste, observador a sudeste olhando para noroeste (a posição clássica do caçador) [C]. No hemisfério sul espelha-se leste–oeste.

### 1.1 Base livre de chuva (rain-free base, base da corrente ascendente)

- **O que é**: a parte de baixo da corrente ascendente, horizontal, sem precipitação visível por baixo [L, NWS Fort Worth; NWS Norman avisa que pode cair granizo dali].
- **Altura**: 500 a 1500 m; tornados significativos preferem base **abaixo de ~1000 m** [C, Thompson et al. 2003]. Para a cena: `z_base` entre 600 e 1000 m é o intervalo defensável.
- **Forma**: não é plana. Em [V 2, 5, 16] a base ondula dezenas de metros em escalas de centenas de metros, com textura de bolhas viradas para baixo. Num raio de 1 a 3 km em volta do tornado costuma ser **circular e em degraus** (o mesociclone baixo) [L, guias NWS: "circular look often indicates low-level rotation"].
- **Cor e luz**: ardósia, cinza-azulado escuro; 15 a 25 vezes mais escura que a faixa do horizonte nas fotos [V 1, 2, 4; I]. Mais escura ainda na direção do núcleo de chuva, mais clara na direção da fenda clara.
- **Movimento**: a base inteira gira devagar (minutos por volta) e os elementos convergem para a nuvem-parede [C].

### 1.2 Nuvem-parede (wall cloud)

- **O que é**: rebaixamento localizado e persistente da base, sob a corrente ascendente mais forte; é de onde o tornado sai [L, NWS spotter guide].
- **Tamanho**: de uma fração de milha a mais de 5 milhas (0,3 a 8 km) de largura [L, Wikipedia *Wall cloud*]. O típico de foto é 1 a 3 km [C].
- **Quanto desce**: nenhuma fonte lida dá número. Nas fotos, 1/4 a 1/2 da distância base–chão [V 3, 4, 11; I]. Com `z_base` = 800 m: 150 a 400 m de rebaixamento.
- **Forma**: bloco ou tigela invertida, **não** cone. Lado voltado para a chuva costuma ser inclinado (por ali entra a cauda); lado da fenda clara é abrupto [V 4, 6; I].
- **Textura**: turbulenta, em blocos, com a **borda de baixo esfarrapada** e fiapos pendentes [V 3, 4]. Pouco antes do tornado ela "aperta" e uma feição baixa pode ficar lisa/laminar [L, NWS Birmingham].
- **Movimento**: sobe e gira ao mesmo tempo [L, Wikipedia]. Fragmentos de **scud** nascem abaixo dela e sobem até se colar na base: é assim que a nuvem-parede cresce [L, Wikipedia]. Persistir 10 minutos ou mais com rotação visível é o sinal de alerta [L, NWS Rapid City]. O tornado costuma vir 10 a 20 min depois da nuvem-parede [L, Wikipedia].
- **Nuvem de cauda (tail cloud)**: faixa horizontal baixa, ligada à nuvem-parede, apontando para o núcleo de chuva; o ar se move **para dentro** dela, quase na horizontal, com subida onde ela encontra a parede [L, Wikipedia; V 6]. Proporção vista: 5:1 a 10:1 (comprimento:altura) [V 6].
- **Cor**: igual ou mais escura que a base; o flanco voltado para a fenda clara pega luz lateral e fica 2 a 3 vezes mais claro [V 4; I].

### 1.3 Funil de condensação

Detalhado no §2. Aqui só a ligação: o funil **sai do ponto mais baixo da nuvem-parede** e alarga em curva contínua até virar a própria nuvem-parede [V 2, 4, 10, 11]. Nenhuma das 17 fotos mostra um funil saindo direto de uma laje plana com um anel ou disco em volta.

### 1.4 Nuvem de detritos e poeira

- Forma de **tigela ou cogumelo baixo** colado ao chão, 3 a 5 vezes mais larga que o funil no ponto de contato, altura de 10 a 20% da altura do funil [V 2, 10; I]. Em tornado violento ela sobe e envolve o funil como uma **bainha** translúcida [V 12].
- É **translúcida e granulada**, não uma nuvem lisa: vê-se o horizonte através dela [V 2, 10]. Legenda da Wikipedia para a foto de Anadarko: tubo fino + nuvem de poeira translúcida em volta da base [L].
- Cor = cor do solo (§2.4). Sempre mais quente (marrom, ocre, oliva) que o funil.
- Existe mesmo sem funil visível até o chão: o redemoinho de poeira é a prova do tornado [L, NWS *tor_life*].

### 1.5 Fenda clara e RFD (clear slot / rear flank downdraft)

- O ar seco da RFD desce, aquece e **evapora a nuvem**, abrindo um recorte de céu claro em forma de **ferradura** na base, que envolve a nuvem-parede por trás; o tornado se forma no lado norte da ferradura [L, NWS spotter guide *supercell2*].
- Visualmente: uma área de céu creme/branco, a mais brilhante da cena, **curva**, encostada na nuvem-parede [V 3, 4]. É ela que desenha a silhueta do funil em contraluz [V 1 embaixo].
- Na dissipação a RFD dá a volta inteira, corta a alimentação e entorta o tornado (§2.3) [L, NWS *tor_life*; Wikipedia].

### 1.6 Cortina de chuva e granizo (FFD, forward flank downdraft)

- A região principal de chuva fica a norte/nordeste/leste da corrente ascendente [L, NWS]. Do chão é uma **parede leitosa** que apaga o horizonte.
- Aparência: véu **mais claro que a nuvem** e mais escuro que a fenda clara, com estrias verticais ou levemente inclinadas; borda de baixo encosta no chão [V 1, 3, 16].
- Em supercélula HP a chuva dá a volta e esconde o tornado (§3.7) [L, NWS].
- Granizo forte deixa o núcleo com tom branco-esverdeado [C].

### 1.7 Mesociclone com estrias ("nave-mãe")

- Estrias = sulcos ou canais na nuvem, paralelos ao escoamento, vistos em corrente ascendente em rotação; dão o aspecto de **poste de barbeiro / saca-rolhas** [L, dicionário do NWS Fort Worth].
- Visto de 5 a 20 km: pilha de discos lisos, mais largos em cima [V 5]. Do vilarejo (sob a base) **isso não aparece**; no máximo vê-se a borda em degraus da base circular [I].
- São **laminares**: superfícies lisas, com gradiente suave, sem couve-flor [V 5, 14].

### 1.8 Nuvem-prateleira (shelf cloud)

- Arco baixo na frente de rajada, liso e em camadas na face da frente, turbulento e escuro por baixo [V 14]. É confundida com nuvem-parede, mas é do **fluxo de saída**, não gira em torno de eixo vertical e avança em linha [L, Wikipedia].
- Para o simulador: só interessa no furacão (bandas) ou como pano de fundo. No Twisters a "shelf cloud" foi a camada lenta à qual a nuvem-parede se liga e que casa com o céu HDRI [L, befores & afters].

### 1.9 Tabela-resumo (alvo para a cena de 256 m de caixa + céu analítico)

| Elemento | Dimensão típica | Textura | Luminância relativa (horizonte claro = 1) | Movimento |
|---|---|---|---|---|
| Faixa clara do horizonte / fenda clara | 3 a 10° de altura angular | lisa, com estrias de chuva | **1,0** | parada |
| Base livre de chuva | `z_base` 600–1000 m, ondulação ±30–80 m [I] | bolhas para baixo, 100–500 m | 0,04 – 0,08 | gira em minutos |
| Nuvem-parede | 0,3–3 km de largura, desce 150–400 m | blocos; borda de baixo esfarrapada | 0,03 – 0,08 (flanco iluminado até 0,2) | sobe + gira, 1 volta em 2–10 min |
| Cauda | 5:1 a 10:1 | esfarrapada | 0,03 – 0,06 | escoa para dentro |
| Cortina de chuva | km de largura | véu com estrias verticais | 0,3 – 0,5 | deriva lenta |
| Funil iluminado de frente | ver §2 | lisa a esfarrapada | 0,4 – 0,6 | ver §4 |
| Funil em contraluz | | | 0,015 – 0,05 | |
| Nuvem de detritos | 3–5× o funil no chão | granulada, translúcida | 0,08 – 0,2 | centrifuga e sobe |
| Chão sob a tempestade | | | 0,03 – 0,08 (em luz: 0,15 – 0,3) | |

## 2. Tipos de funil e como ler cada um

### 2.1 Formas

| Tipo | Largura no chão / largura na base | Largura / altura | Superfície | Exemplo |
|---|---|---|---|---|
| **Corda** (rope) | ~1 (espessura constante) | 1/30 a 1/80 [V 8] | lisa a trançada; eixo sinuoso, às vezes com trecho horizontal [L, weather.com] | LaGrange 2009 [V 8]; fim de Dodge City 2016 [L] |
| **Cone** | 1/4 a 1/5 [V 2, 10] | 1/5 a 1/2 | lisa quando limpo; mais comum | Elie 2007 [V 2], Anadarko 1999 [V 10], Waurika 1976 [V 1] |
| **Tubo / chaminé** (stovepipe) | 0,6 a 1 [V 7; L, Wikipedia "quase cilíndrico"] | 1/4 a 1/2 | geralmente forte; bordas quase verticais | Yuma [V 7]; Dodge City 2016, "fat stovepipe" branco [L, stormhighway] |
| **Cunha** (wedge) | ≥ 1 | **≥ 1** (definição: tão largo no chão quanto alto) [L] | massa escura, sem detalhe | Elkhorn 2024 [V 9], Binger 1981 [V 17], Moore 2013 [V 16], El Reno 2013 [L] |
| **Ampulheta** | largo no chão, estreito no meio, largo em cima | — | funil de condensação + bainha de detritos larga embaixo | Dimmitt 1995 de perto [V 12] |
| **Multivórtice** | bojo comum + 2 a 6 filetes | — | filetes finos girando em volta do centro | Dallas 1957 [V 11]; Jarrell 1997, Cullman 2011, El Reno 2013 [L] |

Média de largura nos EUA: ~150 m; cunhas passam de 1,6 km; recorde El Reno 2013, 4,2 km [L, Wikipedia].

**Perfil recomendado** [I]: raio do funil em função da altura como potência, não como cone reto nem como degrau:

```
r(z) = r_chão + (r_parede − r_chão) · (z / z_base)^n      n ≈ 2 a 3 (cone), n ≈ 6 (tubo), n ≈ 1 (cunha)
```

com `r_parede` = raio da nuvem-parede (não um disco à parte) e `z_base` deslocado para baixo dentro dela. Isso já sai de graça da condição física do projeto (`déficit ≥ ρ·g·(z_base − z)`) **se** a nuvem-parede for modelada como abaixamento local de `z_base` perto do eixo.

### 2.2 Lisa × esfarrapada

- **Lisa/laminar**: ar úmido, pouco detrito, vórtice de uma célula, luz frontal. Borda nítida, sombreamento suave, **sem estrias** [V 2, 8, 10].
- **Esfarrapada/turbulenta**: cunhas e multivórtices, ar com chuva, muito detrito, quebra do vórtice chegando ao chão [L, Wikipedia *Multiple-vortex*]. Borda sem contorno definido [V 7, 9, 17].
- **Regra prática** [I]: quanto maior o tornado e mais chuva em volta, mais mole e escura a borda. Um parâmetro só, "nitidez" (0 = cunha na chuva, 1 = cone de Elie), deveria controlar: amplitude da erosão de borda, densidade da névoa em volta, opacidade da bainha.
- Os tornados **não ficam todos verticais**: os menores curvam e tocam o chão em ângulo [L, Lai/ILM em befores & afters].

### 2.3 Eixo: inclinação e dissipação

- Maduro: quase vertical [L, NWS]; na prática 0 a 25° [V 2, 10].
- Dissipação: a RFD passa por baixo, o tornado toma a forma do bojo da RFD e **inclina**; vira corda "em cobra" ou "cauda de escorpião" [L, NWS *tor_life*]. O afinamento não quer dizer vento fraco: pode até acelerar por conservação de momento angular [L, Wikipedia].
- Para o shader [I]: eixo como curva `c(z)` (deslocamento horizontal em função da altura) em vez de reta. Dois ou três harmônicos lentos bastam; amplitude crescendo com a fase de dissipação.

### 2.4 Bainha, cor do solo e colarinho

- **Cor**: funil que pega pouco detrito é cinza a branco; funil lento que engole muita terra é mais escuro e toma a cor do detrito; nas Grandes Planícies pode ficar **vermelho** pelo solo; sobre água, branco ou azulado [L, Wikipedia *Tornado*].
- Vistos: oliva-acastanhado em Elie [V 2]; quase preto translúcido em Anadarko [V 10]; oliva-marrom em Dimmitt [V 12]; marrom-arroxeado em Binger [V 17]. Dodge City: funil branco com detrito preto/marrom sobre trigo verde [L, stormhighway].
- **Sugestão de paleta de solo** (albedo, RGB linear, estimativa [I]): terra vermelha `(0,30 0,12 0,06)`; terra preta úmida `(0,04 0,035 0,03)`; poeira clara/seca `(0,45 0,38 0,28)`; solo arado médio `(0,18 0,13 0,08)`. O ideal é amostrar a cor do próprio material `ground` sob o tornado.
- **Colarinho**: alargamento no topo onde o funil entra na nuvem-parede, muitas vezes com fiapos de scud pendurados ao lado [V 2]. É uma curva suave de raio grande (centenas de metros), não um disco.
- **Camada fina de vapor** em volta do funil: o Twisters modelou como camada separada do funil [L, befores & afters]. Dá a borda mole.

### 2.5 Casos nomeados

| Caso | O que ilustra | Procedência |
|---|---|---|
| Elie, Manitoba, 22/06/2007 (F5) | Cone liso, branco, sobre horizonte estourado; nuvem de detritos baixa e larga | [V 2] |
| Waurika, OK, 30/05/1976 | Mesma hora, dois lados: claro × preto | [V 1; L] |
| Dimmitt, TX, 02/06/1995 | De perto, contraluz, bainha de poeira, céu esverdeado | [V 12] |
| Anadarko, OK, 03/05/1999 | Cone inclinado, poeira translúcida | [V 10; L] |
| Moore, OK, 20/05/2013 (EF5) | Cunha ardósia com véu de chuva claro ao lado e primeiro plano em luz | [V 16] |
| Binger, OK, 22/05/1981 | Cunha escura cor de poeira, sem detalhe | [V 17] |
| Elkhorn, NE, 26/04/2024 | Cunha que se confunde com a base | [V 9] |
| LaGrange, WY, 05/06/2009 | Corda em S | [V 8] |
| El Reno, OK, 31/05/2013 | Sem funil completo: **cortina de chuva translúcida em rotação**, 4,2 km, subvórtices a até ~78 m/s de translação, mudou de 9 para 25 m/s de avanço em minutos | [L, Wikipedia] |
| Dodge City, KS, 24/05/2016 | Chaminé gorda **branca** com detrito escuro; depois corda sólida; vários tornados ao mesmo tempo | [L, stormhighway via busca] |
| Tuscaloosa, AL, 27/04/2011 (EF4) | Cunha com vórtices horizontais saindo como linhas finas | [L, Wikipedia *Multiple-vortex*] |
| Jarrell, TX, 1997 | Subvórtices "andando" (foto *Dead Man Walking*) | [L] |
| Campo, CO, 31/05/2010; Rozel, KS, 18/05/2013 | Cones/chaminés fotogênicos em ar seco, com fenda clara nítida | [C]; só confirmei que existem e a categoria |

## 3. Luz e cor

### 3.1 Branco de um lado, preto do outro

- "Contraluz (sol atrás do tornado): muito escuro. Sol nas costas do observador: cinza ou branco brilhante" [L, Wikipedia; V 1].
- **Por quê** [I, física de nuvem]: gota de nuvem espalha quase sem absorver (albedo de espalhamento simples ≈ 1) e muito para frente. Um funil de 50 a 200 m é opticamente **espesso** (dezenas de livres caminhos médios). Luz frontal: a superfície devolve a luz por espalhamento múltiplo → branco. Contraluz: o que chega ao observador teria de atravessar o funil → quase nada → silhueta. A borda fina deixa passar luz espalhada para frente → **contorno claro** (silver lining), visível só quando o sol está perto da linha de visada e o fundo não está estourado.
- **Consequência para o shader**: se o funil é sempre claro, falta auto-sombreamento (marcha até a luz) e/ou a luz ambiente está alta demais. Se nunca fica branco de frente, falta espalhamento múltiplo.

### 3.2 A faixa clara no horizonte

Em 9 das 12 fotos de tornado vistas, o elemento mais brilhante é uma faixa creme entre a base e o chão [V 1, 2, 3, 4, 6, 10, 11, 12, 17]. É céu além da tempestade (ou a fenda clara) visto por baixo da base. **Sem ela o funil não tem contra o que se recortar.** Altura angular vista: 3 a 15°. O Twisters ligava a nuvem ao painel de céu HDRI justamente nessa junção [L].

### 3.3 Verde e azul-petróleo

- Duas teorias: (Bohren) a água/gelo absorve um pouco de vermelho, e uma nuvem muito espessa transmite luz azulada; (Fraser) a tempestade é fundo escuro para luz do ar avermelhada do fim de tarde. Estudo conjunto favorece a combinação: luz solar avermelhada filtrada por muita água azulada dá verde [L, Scientific American; colóquio de Bohren na NASA].
- Gallagher mediu: não é uma "lâmpada verde", é um **desvio sutil de azul para verde junto com queda de luminância**; gotas menores → azul-esverdeado, maiores → amarelo-esverdeado; **não** prevê granizo nem tornado [L].
- Visto: verde-petróleo em [V 1 topo, 12, 14], verde-água no interior de [V 5].
- Para o shader [I]: tingir a **luz transmitida** pela nuvem espessa (não a refletida) com algo como `exp(−k·τ·(1,0 0,35 0,45))` normalizado, ou simplesmente um tom `(0,55 0,85 0,80)` multiplicando a luz ambiente que vem de cima sob o núcleo. Só no fim de tarde e só nas partes escuras.

### 3.4 Interior do funil

Oco, com pressão muito baixa no centro; quem viu o interior o viu iluminado por relâmpago [L, Wikipedia]. De fora, o "interior escuro" aparece em funis translúcidos como **bordas mais densas que o centro** (tubo visto de lado: caminho óptico maior na borda) [C]. Um perfil de densidade em casca (máximo perto de `r ≈ r_funil`, menor no eixo) reproduz isso e ainda poupa passos.

### 3.5 Tornado envolto em chuva

A chuva em volta reduz o contraste até sumir: El Reno era uma cortina translúcida em rotação, sem funil completo [L]; Yuma mostra o funil *mais escuro* que o véu atrás e sem base visível [V 7]; Moore tem o véu leitoso ao lado [V 16]. A chuva é **mais clara que a nuvem** porque gotas grandes espalham pouco por unidade de massa: o véu é fino opticamente e deixa passar a luz do horizonte [I]. Modelar como névoa de extinção baixa (visibilidade de 1 a 5 km no entorno, 200 a 500 m no núcleo) com cor da faixa do horizonte atenuada.

### 3.6 Pôr do sol e noite

- Pôr do sol: amarelo, laranja e rosa no funil [L, Wikipedia]; scud e parte baixa alaranjados, parte alta fria [V 5]. Sol abaixo da base ilumina o funil **de lado e por baixo** enquanto a base fica escura: é a condição de maior contraste [I].
- Noite: invisível, salvo relâmpago (silhueta por um a poucos quadros contra o clarão difuso na nuvem) e *power flashes* azul-esverdeados no chão [C]. O Twisters passou a traçar e sombrear relâmpago de verdade [L, artofvfx].

### 3.7 Luminâncias relativas e paleta (estimativa [I] sobre [V])

Método: cor média a olho em cada região do JPEG, convertida de sRGB para linear; luminância `Y = 0,2126 R + 0,7152 G + 0,0722 B`; normalizada pela faixa clara do horizonte. Fotos comprimem as sombras, então as razões reais de cena podem ser **menores** nos escuros (um preto de foto pode ser 0,03 em vez de 0,015).

| Elemento | sRGB visto (0–255) | RGB linear | Y relativa |
|---|---|---|---|
| Faixa clara do horizonte / fenda clara | 235 235 205 | 0,83 0,83 0,61 | **1,00** |
| Cortina de chuva (véu) | 150 160 160 | 0,31 0,35 0,35 | 0,42 |
| Funil iluminado de frente, lado claro (Elie) | 175 180 175 | 0,43 0,46 0,43 | 0,56 |
| Mesmo funil, lado de sombra | 120 128 130 | 0,19 0,22 0,22 | 0,26 |
| Funil com sol nas costas, dia fechado (Waurika topo) | 130 160 165 | 0,22 0,35 0,38 | 0,40 |
| Céu atrás dele na mesma foto | 70 105 110 | 0,06 0,14 0,16 | 0,15 |
| Nuvem-parede, flanco voltado para a fenda clara | 95 110 120 | 0,11 0,16 0,19 | 0,19 |
| Base ardósia | 55 65 75 | 0,038 0,053 0,070 | 0,063 |
| Base sob o núcleo (verde-petróleo escuro) | 35 50 55 | 0,017 0,032 0,038 | 0,036 |
| Funil em contraluz | 28 30 28 | 0,012 0,013 0,012 | 0,016 |
| Nuvem de detritos (oliva-marrom) | 95 85 60 | 0,11 0,09 0,045 | 0,11 |
| Chão sob a tempestade (pasto) | 60 70 40 | 0,045 0,061 0,021 | 0,07 |
| Scud iluminado pelo pôr do sol | 190 140 90 | 0,52 0,26 0,10 | 0,38 |

**Razões que o render tem de respeitar** [I]:

1. horizonte : base ≈ **15 : 1** (aceitável 8 a 25);
2. funil de frente : base ≈ **6 a 9 : 1**;
3. lado claro : lado de sombra do mesmo funil ≈ **2 : 1** com luz lateral [V 2];
4. funil de frente : funil em contraluz ≈ **10 a 30 : 1** (o mesmo funil, girando a câmera 180°) [V 1];
5. funil em contraluz ≤ base (silhueta: tão escuro ou mais escuro que a nuvem de cima) [V 1, 12];
6. chuva entre funil-claro e base: 0,3 a 0,5.

Ordem de grandeza absoluta [C]: céu claro de horizonte ~5 000 a 10 000 cd/m²; base de tempestade severa ~200 a 600 cd/m²; iluminância no chão cai de ~20 000 lux (nublado comum) para ~1 000 lux ou menos sob o núcleo.

## 4. Movimento

Nenhum vídeo foi visto. Onde há número, é conta com o modelo do projeto ou [C].

- **Rotação do funil** [I]: período aparente `T = 2π·r / v_θ` na superfície visível. Corda (r 10 m, 40 m/s): ~1,5 s. Cone EF3 (r 50 m, 65 m/s): ~5 s. Cunha (r 400 m, 80 m/s): ~30 s. Por isso cunha parece "lenta" e corda parece "nervosa". **Não acelerar a animação do ruído além do campo de vento**: use a velocidade da própria textura `wind_vel`.
- **Rotação diferencial**: fora do raio do núcleo, `Ω ∝ 1/r²`; as feições se **esticam em espirais** em menos de uma volta [I]. Feição que dá a volta inteira sem deformar denuncia textura rígida girando.
- **Subida em espiral**: a superfície do funil sobe além de girar. Fotogrametria + radar existem para LaGrange 2009 (Wakimoto et al.), mas não consegui os valores [L, só o resumo]. Hipótese de trabalho [C]: `w` de 20 a 50% de `v_θ` na superfície, ou seja, hélice com 10 a 25° de passo. Usar o `w` do próprio solver.
- **Nuvem-parede**: 1 volta em 2 a 10 min (10 a 20 m/s a 0,5–1,5 km de raio) [I]. A olho nu é um giro lento porém evidente; "rápido" nos guias é ~1 volta por minuto [C].
- **Scud subindo**: fragmentos se formam 100 a 300 m abaixo da base e sobem até colar nela [L, Wikipedia *Wall cloud*]. Velocidade de subida 5 a 15 m/s [C]. Vida de um fragmento: 20 a 60 s [I].
- **Cauda**: escoa para dentro da nuvem-parede a 10 a 25 m/s [C].
- **Pulsação e ondas**: o funil alarga e estreita em segundos conforme a umidade e a pressão variam; ondas sobem pela superfície [C]. No Twisters, "manter a energia e os detalhes vivos" exigiu preservar vorticidade e somar uma simulação secundária com turbulência wavelet [L].
- **Subvórtices**: 2 a 6 [C]; giram em volta do centro, acrescentam mais de 45 m/s ao vento [L, Wikipedia]; em El Reno alguns transladavam a ~78 m/s, outros ficavam quase parados [L]. Visíveis só quando condensação e detrito estão equilibrados [L].
- **Nuvem de detritos**: o material entra rasante em espiral, sobe junto ao funil e é **centrifugado** para fora; por isso a bainha é mais larga embaixo e some com a altura [C; V 12]. O Twisters desenhou no chão o influxo em espiral [L].
- **Estrias helicoidais: reais ou artefato?** [I] Reais em duas situações: (a) estrias **do mesociclone**, a quilômetros, lisas e quase horizontais [L; V 5]; (b) faixas de detrito/poeira e subvórtices enrolados na bainha, irregulares e que mudam em segundos. **Nenhuma das fotos de funil vistas tem estrias regulares** [V 1, 2, 7, 8, 10]: o cone limpo é liso. Faixas periódicas, de mesmo espaçamento, estáveis no tempo, são artefato (ruído de uma oitava só em coordenada cilíndrica, ou seno). Se houver faixas, têm de ser de baixo contraste (≤ 15%), irregulares, inclinadas no passo da hélice local e de vida curta.

## 5. Vista de dentro e de muito perto

- **Will Keller, Greensburg (KS), 22/06/1928**, publicado por A. Justice na *Monthly Weather Review* 58(5), 1930 [L, watchers.news e futilitycloset]: a ponta do funil levantou do chão ao passar por cima dele. Abertura circular de 15 a 30 m de diâmetro, subindo pelo menos 800 m; **paredes de nuvem em rotação rápida**; interior **oco**; relâmpagos em zigue-zague de um lado ao outro, sem os quais não daria para ver; **pequenos funis se formando e se soltando na borda inferior**, com som de assobio/chiado; calmaria súbita e cheiro forte de gás.
- **Roy Hall, McKinney (TX)**, relato na *Weatherwise* (1951). **A data diverge entre as fontes**: 3/5/1943 (Science Frontiers), 1948 e 1951 (outras); o tornado de McKinney historicamente registrado é o de 3/5/1948 [C]. Descrição [L, Science Frontiers]: borda inferior a ~6 m do chão; parede **opaca, ~3 m de espessura**, superfície interna "tão lisa e uniforme que parecia o interior de um cano esmaltado"; ~140 m de largura embaixo, mais largo em cima, visível por mais de 300 m; a coluna parecia feita de **anéis empilhados** que deslizavam um sobre o outro em ondulação de cima para baixo (o topo inclinava para sudeste); uma **nuvem brilhante no centro**, sem tocar as paredes, cintilando como luz fluorescente; luz azulada.
- **Sonda de Tim Samaras**: Manchester (SD) 2003 e Storm Lake (IA) 11/06/2004; o centro passou a ~3 m da sonda com câmeras; as fontes lidas só dizem que as imagens mostram o vento rente ao chão, os detritos e o movimento do funil [L, AMNH, National Geographic]. Não achei descrição visual quadro a quadro.
- **TIV / Dominator**: não achei fonte textual. [C] Relato usual: a 50 m o funil deixa de ser objeto e vira **parede de névoa e chuva correndo de lado**; visibilidade de poucos metros; cor cinza-marrom do solo; nenhum "olho calmo" em tornado pequeno.
- Ressalva: o NSSL diz que tornado não tem olho como o de furacão; há estrutura interna complexa e movimento descendente no eixo [L, watchers.news citando o NSSL].

**Para o shader** [I]: a câmera dentro do funil deve ver (1) casca densa com face interna lisa e parede externa esfarrapada; (2) centro com densidade baixa, não zero; (3) anéis: modulação fraca de raio com a altura, que desliza; (4) pequenos vórtices na borda de baixo; (5) luz vinda de cima e de relâmpago, não do sol.

## 6. Furacão visto do chão no vilarejo

Fotos de chão em furacão não foram vistas (a busca só devolveu miniaturas e imagens de satélite). Quase tudo aqui é [L] de resumo ou [C].

- **Sequência** [L, FAQ H5 do NOAA/AOML, lido só pelo resumo da busca; a página devolveu 403]: nuvens baixas aparecem e trazem rajadas de chuva (squalls) antes da tempestade; o teto vai baixando; perto do pico, se o olho passa, o vento afrouxa e **o céu clareia**; depois chuva e vento voltam do lado oposto.
- **Céu**: cinza uniforme, sem estrutura legível, sem funil e sem base definida. Teto de 150 a 500 m, com **scud (fractus) mais baixo ainda, a 100–300 m** [C]. Não há nuvem-parede nem fenda clara.
- **Velocidade aparente do scud** [I]: as nuvens andam com o vento logo acima da camada limite, 40 a 70 m/s num furacão maior. A 300 m de altura, 50 m/s são ~10°/s no zênite: uma nuvem cruza o céu inteiro em 15 a 20 s. É a principal pista visual de que é furacão e não temporal comum.
- **Chuva**: horizontal, em lençóis [L, relatos de Harvey 2017 e Ian 2022]. Em Jeanne 2004 um repórter mal via uma câmera a ~30 m [L, transcrição CNN]. Faixa de trabalho [C]: visibilidade de 100 a 500 m na parede do olho, 1 a 3 km entre bandas.
- **Spray e névoa**: perto da costa a camada dos primeiros metros vira névoa branca de água arrancada [C]. No vilarejo sem mar: chuva pulverizada nos telhados e no asfalto, formando véus rasantes que correm com as rajadas.
- **Bandas (squalls)**: chegam em ondas; cada banda traz escurecimento, chuva forte e rajada por 5 a 30 min, com trechos mais claros e de chuva fraca entre elas [C]. A frente de cada banda pode ter nuvem-prateleira baixa [C].
- **Parede do olho por dentro (efeito estádio)**: as nuvens da parede se abrem para fora com a altura, e o olho parece um estádio; olho típico de 30 a 65 km; dentro, vento fraco, quase sem chuva; em tempestades fortes céu limpo, em fracas nuvens baixas [L, Wikipedia *Eye*]. Visto de avião: paredão branco inclinado sob céu azul-cobalto, com estratocúmulos no fundo [V 15]. **Do chão** [I]: anel de nuvem branco-acinzentada em toda a volta do horizonte, subindo 30 a 60° de elevação, disco de céu azul ou leitoso em cima, luz do sol direta. Mesovórtices na parede [L].
- **Luminância e cor** [I]: céu quase isotrópico, cinza neutro levemente frio, linear ~`(0,30 0,33 0,35)` em relação ao horizonte claro do §3.7 (Y ≈ 0,3); sob banda forte cai para 0,08 a 0,12; scud 20 a 40% **mais escuro** que o fundo; chuva e spray **mais claros** que o fundo distante (névoa aditiva); chão molhado escuro com reflexo especular do céu. Contraste global baixo (2:1 a 4:1), o oposto do tornado.

**Receita para o shader** [I]: (1) camada de nuvem baixa de cobertura total com base ondulada, **sem** buraco nem funil; (2) segunda camada de fractus, cobertura de 30 a 60%, advectada rápido pelo vento; (3) névoa de chuva com extinção modulada no tempo por um envelope de bandas (período de 2 a 10 min de simulação) e por rajadas (segundos); (4) riscos de chuva quase horizontais (partículas existentes) com a inclinação `atan(v_vento / v_queda)`, queda de 6 a 9 m/s [C], ou seja, 80° ou mais da vertical acima de 40 m/s; (5) opcional: modo "olho" com parede distante analítica e céu aberto.

## 7. Como o cinema e os jogos fazem

### 7.1 O que os breakdowns dizem sobre o look do funil

- **Twister (1996)**: funil = malha com shader de **camadas de ruído fractal**, superfície de nuvem e **borda mole**; poeira = sistema de partículas [L, artofvfx].
- **Twisters (2024, ILM)** [L, befores & afters; artofvfx; SIGGRAPH]:
  - Cada tornado em **camadas**: funil; camada fina de vapor em volta; campo de terra levantada; detritos rígidos; **nuvem-parede ligando o funil a uma nuvem-prateleira mais lenta**; prateleira casada com o céu HDRI; no chão, o influxo em espiral.
  - Referência: uma ou duas imagens-chave por tornado para dar "caráter"; filmagens de caçadores.
  - **Luz como dramaturgia**: cenas "seguras" com luz frontal clara; perigo com **contraluz** ou tornado escondido no tempo.
  - O tornado fica **dentro de ar carregado**: umidade e partículas difundem o fundo; cada elemento é equilibrado contra essa névoa.
  - Detalhe: solver próprio (ILM Pyro), preservação de vorticidade, blocos de simulação montados no render, simulação secundária com turbulência wavelet, partículas em banda estreita para a borda.
  - Nuvens com **espalhamento pré-calculado** e amostrado no shader (~6× mais rápido).
  - Arte conceitual usou textura de **cachoeira em longa exposição** em baixa opacidade para imitar a textura do funil: estrias finas, irregulares, alongadas no escoamento.
- **Into the Storm (2014)** [L, fxguide]: a Method dividiu o tornado em **núcleo, centro em forma de nuvem, casca externa, corpo da supercélula, camada de contato com o chão e tentáculos** (vórtices secundários); rotação definida num layout simples antes da simulação; ruído + volumétricos no Houdini; filmagem de **furacão** como referência de atmosfera e de detrito no ar.

Conclusão [I]: nenhum dos dois faz "um funil". Fazem 5 ou 6 camadas com papéis diferentes, e a ligação com a nuvem de cima é uma camada própria.

### 7.2 Densidade: forma grande + erosão de detalhe (Schneider, Horizon Zero Dawn / Nubis)

Os slides (PDF) não puderam ser abertos nesta pesquisa; o que segue é [C], com a estrutura confirmada por resumos [L].

- Ruído de forma: textura 3D 128³, canal R = **Perlin–Worley** (Perlin dilatado por Worley invertido: mantém a conexão do Perlin e dá o bojo de couve-flor), GBA = Worley em 3 frequências. Ruído de detalhe: 32³ ou 64³, Worley em 3 oitavas. Ruído *curl* 2D para distorcer a base.
- Perfil vertical por tipo de nuvem (gradiente de altura) multiplicando a forma.

```glsl
float remap(float v, float a, float b, float c, float d) { return c + (v - a) / (b - a) * (d - c); }

float forma  = remap(pw, fbm_worley_baixa - 1.0, 1.0, 0.0, 1.0) * perfil_altura(h);
float base   = clamp(remap(forma, 1.0 - cobertura, 1.0, 0.0, 1.0), 0.0, 1.0) * cobertura;
// erosão: tira detalhe só perto da borda (onde 'base' é pequeno); o miolo fica cheio
float erosao = mix(fbm_worley_alta, 1.0 - fbm_worley_alta, clamp(h * 5.0, 0.0, 1.0)); // fiapos embaixo, bojos em cima
float dens   = clamp(remap(base, erosao * k_erosao, 1.0, 0.0, 1.0), 0.0, 1.0);        // k_erosao 0,2 a 0,5
```

**Aplicação ao funil** [I]: tratar a condição física (`déficit − ρ·g·(z_base − z)`, normalizada) como o valor `base` acima e erodir com Worley de alta frequência **advectado**. A borda deixa de ser uma isossuperfície dura e vira esfarrapada onde a margem é pequena, mantendo o miolo liso. `k_erosao` é o parâmetro "nitidez" do §2.2.

### 7.3 Advecção de ruído sem esticar (duas fases)

```glsl
// T = período de reinício (s). No funil: 0,3 a 0,6 de uma volta local.
float f0 = fract(t / T), f1 = fract(t / T + 0.5);
vec3  p0 = p - v * (f0 * T);            // v = vento amostrado em wind_vel (m/s)
vec3  p1 = p - v * (f1 * T) + DESLOC;   // DESLOC fixo: evita as duas fases iguais
float w0 = 1.0 - abs(2.0 * f0 - 1.0);   // peso zero no instante em que a fase 0 reinicia
float n  = mix(ruido(p1), ruido(p0), w0);
```

Notas [I]: (1) a mistura de dois ruídos descorrelacionados perde contraste no meio do ciclo; compensar com `n = (n − 0,5) / sqrt(w0² + (1−w0)²) + 0,5`. (2) No vórtice, vale mais advectar em **coordenadas cilíndricas** com o ângulo `θ − Ω(r,z)·τ` e a altura `z − w·τ`: assim o esticamento em espiral (real, §4) aparece e fica limitado por `T`. (3) Ruído anisotrópico alongado 3:1 a 6:1 na direção do escoamento dá o aspecto de "cachoeira em longa exposição" sem faixas periódicas. (4) Defasar `T` por posição (ruído azul ou hash da célula) para o reinício não pulsar na tela toda.

### 7.4 Iluminação

**Transmitância** (Beer–Lambert): `T = exp(−σ_t · ∫ρ ds)`.

**Função de fase**: Henyey–Greenstein dupla (lóbulo para frente + lóbulo para trás) [L, Frostbite cita fase de dois lóbulos; valores abaixo são sugestão [I]]:

```glsl
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * g * c, 1.5)); }
float fase = mix(hg(cosT, 0.8), hg(cosT, -0.3), 0.3);   // 70% para frente, 30% para trás
// Variante Nubis 2017 [C]: max(hg(cosT, g), brilho_borda * hg(cosT, 0.99 - espalhamento_borda))
```

**"Powder" / Beer-powder** (Schneider 2015) [C]: bordas voltadas para a luz ficam **mais escuras** que o miolo logo atrás, porque há pouca nuvem para espalhar de volta. É o que dá o relevo de couve-flor.

```glsl
float beer   = exp(-d);                 // d = profundidade óptica até a luz
float powder = 1.0 - exp(-2.0 * d);
float E      = 2.0 * beer * powder;     // versão 2015
// Nubis 2017: atenuação com cauda longa, aproxima espalhamento múltiplo
float E2     = max(exp(-d), 0.7 * exp(-0.25 * d));
```

**Auto-sombreamento com poucos passos**: 4 a 6 amostras em direção ao sol, passo crescendo em progressão geométrica, espalhadas num cone; a última bem longe para pegar a sombra da nuvem de cima [C, Schneider usa 6]. No projeto [I]: a marcha de sombra tem de atravessar **a caixa, o trecho analítico e a camada de nuvem com a mesma função de densidade**; sombra calculada só dentro da caixa é candidata forte à emenda horizontal.

**Espalhamento múltiplo aproximado** (oitavas de Wrenninge 2013, como usado por Hillaire no Frostbite [L: os slides de Hillaire citam "[Wrenninge 13]"; fórmula [C]]):

```glsl
// a = atenuação, b = contribuição, c = excentricidade; a <= b mantém a conservação de energia
vec3 L = vec3(0.0); float a = 1.0, b = 1.0, c = 1.0;
for (int i = 0; i < 3; i++) {                       // 2 ou 3 oitavas
    L += b * sol * mix(hg(cosT, 0.8 * c), hg(cosT, -0.3 * c), 0.3) * exp(-a * d);
    a *= 0.5; b *= 0.5; c *= 0.5;
}
```

Efeito: o lado iluminado fica branco de verdade (o funil de Elie) sem clarear o lado de sombra.

**Integração por passo que conserva energia** (Hillaire) [C]:

```glsl
vec3  S    = sigma_s * (L_sol + L_amb);             // espalhamento no passo
float Tp   = exp(-sigma_t * ds);
cor       += trans * (S - S * Tp) / max(sigma_t, 1e-5);
trans     *= Tp;
```

**Luz ambiente com oclusão por densidade** [I, prática comum]: a nuvem embaixo de uma tempestade recebe luz **de baixo e de lado** (horizonte claro, chão), quase nada de cima.

```glsl
float oclusao = exp(-k_amb * dens_borrada);          // mip baixo da densidade, ou 1 amostra para cima
vec3  L_amb   = mix(cor_chao * 0.3, cor_horizonte, peso_lateral) * oclusao;
// cor_horizonte = faixa clara do §3.7; sob a base NÃO usar a cor do zênite
```

### 7.5 Camadas e tipos de nuvem

- Nubis: perfis de altura por tipo (estrato, estratocúmulo, cúmulo) e um mapa de tempo (cobertura, tipo, chuva); protótipo de 2015 em menos de 2 ms no PS4, com um quarto de resolução e reprojeção temporal [L, Guerrilla].
- Frostbite (Hillaire 2016): camada única com *raymarch*, fase de dois lóbulos, oitavas de espalhamento múltiplo, integração conservativa [L parcial + C].
- Flight Simulator 2020: **não há artigo técnico oficial encontrado**; fontes secundárias falam em *raymarch*, 32 camadas de nuvem e reconstrução temporal [L, 80.lv e fóruns]. Tratar como não confirmado.
- DCS World: *raymarch* com reprojeção temporal, quadro não desenhado inteiro num passe só [L, white paper da Eagle Dynamics, pelo resumo].

**Camadas propostas para o Vortex** [I], todas com a **mesma** função de densidade e a mesma iluminação, só mudando o "perfil":

| Camada | Perfil | Ruído | Observação |
|---|---|---|---|
| Laje (base livre de chuva) | `z_base(x,z)` ondulado ±30–80 m; sem limite lateral: some na névoa | Perlin–Worley baixo + erosão para baixo | sem borda circular; escurece para o lado da chuva |
| Nuvem-parede | abaixamento de `z_base` de 150–400 m num raio de 150–600 m em torno do eixo, assimétrico | o mesmo, mais erosão; fiapos | gira com o vento; cauda para o lado da chuva |
| Funil | condição física já existente, com `z_base` local da nuvem-parede | erosão advectada (§7.3) | continua a parede; eixo curvo |
| Scud | manchas sob a parede, subindo | Worley alto, cobertura baixa | 20–60 s de vida |
| Bainha e detritos | densidade do solver (`dens_sources`) | granulado, albedo do solo | absorvente (albedo 0,3–0,6), não branca |
| Chuva (FFD) | névoa analítica num setor | estrias verticais | mais clara que a nuvem |
| Fenda clara | **ausência** de laje numa ferradura atrás da parede | — | abre o céu claro |

### 7.6 Diagnóstico dos defeitos atuais

| Defeito relatado | Causa provável [I] | Referência que mostra o certo |
|---|---|---|
| Funil vira prato/disco chapado no alto com borda dura | o trecho analítico acima da caixa abre o raio até um limite e corta; falta a nuvem-parede para onde ele deveria fundir | [V 2, 4, 10, 11]: colarinho em curva, bojo esfarrapado |
| Emenda horizontal no meio do funil | três trechos de marcha com densidade, ruído, passo ou sombra diferentes no topo da caixa (z = 128 m) | [V] nenhuma foto tem descontinuidade horizontal no funil |
| Base é laje uniforme | plano com densidade constante e sem variação de luz | [V 2, 5, 16]: bolhas, degraus, gradiente claro → escuro |
| Funil liso, claro demais, estrias regulares | sem auto-sombra nem erosão; ambiente alto; ruído de uma oitava em coordenada cilíndrica | [V 1, 7, 12]: escuro em contraluz, baixo contraste; [V 2]: liso **sem** estrias |
| Sem estrutura de tempestade | só existem funil + laje | §1 inteiro |

## 8. Lista de verificação visual (checar em screenshot)

Tirar sempre **dois** screenshots do mesmo instante: sol atrás da câmera e sol atrás do tornado (`--cam` opostas ou sol girado 180°).

| # | Critério objetivo | Como medir | Referência |
|---|---|---|---|
| 1 | A base da nuvem **não tem borda circular** nem fim visível: some em névoa até o horizonte | inspeção em `--cam=wide` e `top` | [V 2, 9, 16] |
| 2 | Existe uma **faixa clara** entre a base e o horizonte, com 3 a 15° de altura, e ela é a região mais brilhante da nuvem/céu | Y máxima do quadro fora do sol | [V 1, 2, 4, 6] |
| 3 | Y(faixa do horizonte) / Y(base) entre **8 e 25** | média de dois retângulos | §3.7 |
| 4 | O funil **se funde** na nuvem-parede sem degrau: o perfil de largura não tem salto maior que 20% entre duas linhas vizinhas a 2% da altura | perfil de largura por linha | [V 2, 10] |
| 5 | **Nenhuma linha horizontal** de descontinuidade (densidade, cor ou ruído) no topo da caixa (z = 128 m) | derivada vertical de Y ao longo do eixo: sem pico isolado | §7.6 |
| 6 | A largura do funil **cresce de forma monótona** do chão até a base (exceto ampulheta por bainha de detritos) | perfil de largura | [V 2, 7, 10] |
| 7 | Existe **nuvem-parede**: abaixamento local de 1/4 a 1/2 da altura base–chão, mais largo que o funil pelo menos 3× | medir na silhueta | [V 3, 4, 11] |
| 8 | A borda inferior da nuvem-parede e da base é **esfarrapada**: o contorno tem irregularidade de pelo menos 3 escalas (dezenas, unidades e frações da largura do funil) | inspeção / espectro do contorno | [V 3, 6] |
| 9 | Com sol atrás do tornado, o funil é **silhueta**: Y(funil) ≤ Y(base) e ≤ 0,1 × Y(faixa do horizonte) | dois retângulos | [V 1, 12] |
| 10 | Mesmo instante, sol atrás da câmera: Y(funil) ≥ **5×** o valor do item 9 | comparar os dois screenshots | [V 1]; Wikipedia |
| 11 | Com luz lateral, o lado de sombra do funil é **1,5 a 3×** mais escuro que o lado iluminado, em gradiente suave | perfil horizontal de Y | [V 2] |
| 12 | Em EF3+ existe **nuvem de detritos** no chão com 3 a 5× a largura do funil no contato e 10 a 20% da altura | medir | [V 2, 10] |
| 13 | A nuvem de detritos tem **matiz do solo** (mais quente que o funil: R/B do detrito > R/B do funil) e é translúcida (vê-se o horizonte através) | amostrar cor | [V 2, 12]; Wikipedia |
| 14 | O funil **não tem faixas periódicas**: nenhum pico dominante no espectro ao longo do eixo; contraste interno ≤ 15% num cone limpo | perfil ao longo do eixo | [V 2, 8, 10] |
| 15 | O eixo **não é uma reta vertical perfeita**: inclinação ou curvatura de pelo menos 3° em EF0–EF2 e na dissipação | ajustar reta ao eixo | [V 2, 8, 10]; ILM |
| 16 | A base tem **variação de luminância** de pelo menos 2:1 entre o lado da chuva e o lado da fenda clara, e relevo visível | dois retângulos | [V 4, 5, 16] |
| 17 | Existe **cortina de chuva** num setor, mais clara que a base e mais escura que o horizonte (0,3 a 0,5), com borda mole | retângulo | [V 1, 3, 16] |
| 18 | Existe **fenda clara** curva encostada na nuvem-parede (céu aberto em ferradura) | inspeção em `wide`/`top` | [V 3, 4]; NWS |
| 19 | Há **scud** abaixo da base perto da parede (fragmentos soltos, mais baixos que a base) | inspeção | [V 2, 3]; Wikipedia |
| 20 | Em cunha (EF4–EF5 largo), o contorno é **mole** e o contraste funil/base é < 1,5:1; lê-se pela silhueta contra a faixa clara | dois retângulos | [V 9, 17] |
| 21 | Em dois quadros separados por 1/4 de volta local, as feições da superfície **se deslocam e se deformam** (não giram como corpo rígido) e também **sobem** | par de screenshots (`--shot-times`) | §4 |
| 22 | Bordas voltadas para a luz mostram o efeito "powder": há relevo (borda um pouco mais escura que o miolo logo atrás), não uma silhueta chapada branca | zoom na borda | Schneider 2015 |
| 23 | Sob a base, a luz ambiente vem do **horizonte**, não do zênite: a face de baixo dos bojos é mais clara que o miolo entre eles apenas perto da faixa clara | inspeção | [V 2, 4] |
| 24 | **Furacão**: não há funil, nem buraco, nem disco; céu de contraste ≤ 4:1; scud mais escuro que o fundo e cruzando o quadro em menos de 20 s; visibilidade horizontal entre 100 m e 3 km variando no tempo | inspeção + par de screenshots | §6 |
| 25 | De dentro do funil: parede interna mais lisa que a externa, centro menos denso que a casca | `--cam=close` no eixo | Keller 1928, Hall |

## 9. O que não foi visto ou confirmado

- **Vídeo**: nenhum. Todo o §4 é texto, conta ou [C].
- **Slides de Schneider (2015/2017) e de Hillaire (2016)**: o PDF não pôde ser lido (binário; o de Hillaire passou do limite de tamanho). As fórmulas do §7 são de memória [C]; **conferir contra os slides** antes de citar como "igual ao Nubis".
- **Quanto a nuvem-parede desce abaixo da base**: nenhuma fonte com número; estimado em fotos.
- **Velocidade de rotação da nuvem-parede e de subida na superfície do funil**: sem número de fonte; o artigo de Wakimoto (LaGrange 2009) existe mas não foi aberto.
- **Fotos de furacão no chão, de El Reno, Tuscaloosa, Campo, Rozel e Dodge City**: não vistas.
- **Relato de Roy Hall**: data conflitante (1943/1948/1951); texto original da *Weatherwise* não lido.
- **TIV/Dominator e sonda de Samaras**: sem descrição visual detalhada em fonte lida.
- **FAQ do NOAA sobre furacão no chão, página da Kansas Historical Society e HowStuffWorks**: devolveram 403; usei só o resumo da busca.
- **Flight Simulator**: sem fonte primária.
- **Luminâncias**: estimadas a olho sobre JPEG; erro de fator 2 é plausível nos escuros.

## 10. Fontes

Meteorologia e observação:

- https://en.wikipedia.org/wiki/Tornado — formas, tamanho, seção "Appearance" (luz frontal × contraluz, cor do solo), ciclo de vida, centro calmo; lista das imagens usadas no §0.
- https://en.wikipedia.org/wiki/Wall_cloud — tamanho (até 8 km), scud subindo, cauda, fenda clara, 10–20 min antes do tornado.
- https://en.wikipedia.org/wiki/Multiple-vortex_tornado — subvórtices, quando são visíveis, vórtices horizontais (Tuscaloosa), exemplos.
- https://en.wikipedia.org/wiki/2013_El_Reno_tornado — 4,2 km, cortina de chuva em rotação sem funil completo, subvórtices a ~78 m/s.
- https://en.wikipedia.org/wiki/Eye_(cyclone) — efeito estádio, diâmetro do olho, céu dentro do olho, mesovórtices.
- https://www.weather.gov/spotterguide/supercell2 — FFD, nuvem-parede, cauda, RFD e fenda clara em ferradura.
- https://www.weather.gov/spotterguide/tor_life — estágios do tornado, inclinação pela RFD, corda, "cauda de escorpião".
- https://www.weather.gov/media/fwd/skywarn/StormSpottersDictionary.pdf — definições de estrias, RFD, bandas de influxo (lido pelo resumo da busca).
- https://www.weather.gov/media/fwd/skywarn/Spotter%20Handout%202022.pdf — nuvem-parede, cauda, base livre de chuva (resumo da busca).
- https://www.weather.gov/oun/stormspotting — "updraft base" em vez de "rain-free base" (resumo da busca).
- https://www.weather.gov/media/lmk/soo/Supercell_Structure.pdf — estrutura de supercélula (PDF **não lido**: binário).
- https://weather.com/storms/tornado/news/2024-04-03-tornado-types-wedge-multivortex-cone-rain-wrapped — tipos de funil e definição de cunha (resumo da busca).
- https://stormhighway.com/dodge-city-kansas-tornadoes-may-24-2016.php — Dodge City 2016: chaminé branca com detrito escuro, corda (só o resumo da busca; a página veio sem texto).
- https://scientificamerican.com/article/fact-or-fiction-if-sky-is-green-run-for-cover-tornado-is-coming — céu verde: Bohren, Fraser, medidas de Gallagher.
- https://scicolloq.gsfc.nasa.gov/Bohren.htm — "Green Thunderstorms", resumo do colóquio de Bohren.
- https://www.aoml.noaa.gov/hrd/tcfaq/H5.html — como é atravessar um furacão no chão (403; só resumo da busca).
- https://prod.transcripts.cnn.com/show/se/date/2004-09-25/segment/02 — Jeanne 2004: chuva de lado, visibilidade de ~30 m (resumo da busca).
- https://escholarship.org/content/qt1md9s51b/qt1md9s51b.pdf — Wakimoto et al., LaGrange 2009, fotogrametria + radar (não aberto).

Relatos de dentro:

- https://watchers.news/epicenter/a-kansas-farmer-looked-straight-up-into-a-tornado-in-1928-and-saw-a-hollow-tube-at-least-half-a-mile-tall-its-walls-lit-by-constant-flashes-of-lightning/ — Keller 1928 em detalhe, citação da *Monthly Weather Review* 58(5):205–206, ressalvas do NSSL.
- https://futilitycloset.com/2007/06/11/twister-vision — trecho do relato de Keller (dimensões, relâmpagos).
- https://science-frontiers.com/sf052/sf052g18.htm — Roy Hall: parede lisa "de cano esmaltado", anéis, nuvem brilhante no centro (data dada como 1943).
- https://amnh.org/exhibitions/natures-fury-natural-disasters/tornadoes/natures-fury-caught-on-camera e https://www.nationalgeographic.com/environment/article/inside-tornadoes — sondas de Samaras (resumo da busca).

VFX:

- https://beforesandafters.com/2025/05/16/twisters-what-went-into-a-storm — Twisters: camadas do tornado, contraluz como ameaça, ILM Pyro, espalhamento pré-calculado, textura de cachoeira.
- https://artofvfx.com/twisters-ben-snow-production-vfx-supervisor-ilm — entrevista de Ben Snow; como era o funil de 1996 (ruído fractal + borda mole).
- https://blog.siggraph.org/2024/12/the-special-and-visual-effects-behind-twisters.html/ — Twisters no SIGGRAPH: referência de caçadores, blocos volumétricos (resumo da busca).
- https://www.fxguide.com/?p=52513 — Into the Storm: componentes da Method, referência de furacão, fire-nado da Digital Domain.

Renderização de nuvens:

- https://www.advances.realtimerendering.com/s2015/The%20Real-time%20Volumetric%20Cloudscapes%20of%20Horizon%20-%20Zero%20Dawn%20-%20ARTR.pdf — Schneider & Vos 2015: Perlin–Worley, erosão, Beer-powder, HG, 6 amostras de luz (PDF **não lido**).
- https://www.guerrilla-games.com/read/nubis-authoring-real-time-volumetric-cloudscapes-with-the-decima-engine — Nubis 2017: resumo, < 2 ms no PS4, links dos slides e do gerador de ruído.
- https://advances.realtimerendering.com/s2022/SIGGRAPH2022-Advances-NubisEvolved-NoVideos.pdf e https://advances.realtimerendering.com/s2023/Nubis%20Cubed%20(Advances%202023).pdf — Nubis Evolved e Nubis³ (não abertos; para quem for voar por dentro da nuvem com voxels).
- https://media.contentapi.ea.com/content/dam/eacom/frostbite/files/s2016_pbs_frostbite_sky_clouds.pdf — Hillaire 2016, Frostbite: fase dupla, oitavas de espalhamento, integração conservativa (PDF **não lido**: tamanho).
- https://blog.selfshadow.com/publications/s2020-shading-course/hillaire/s2020_pbs_hillaire_slides.pdf — Hillaire 2020: nuvem usa espalhamento múltiplo de "[Wrenninge 13]" (resumo da busca).
- https://github.com/adrianpolimeni/RealTimeVolumetricClouds — implementação de estudo: texturas 128³/64³, Perlin + Worley, Beer + HG, ruído azul no início do raio.
- https://publications.lib.chalmers.se/records/fulltext/241770/241770.pdf — tese (Chalmers) sobre nuvens volumétricas em tempo real (não aberta; boa fonte secundária das fórmulas).
- https://80.lv/articles/microsoft-flight-simulator-2020-redefining-game-production/ — Flight Simulator: 32 camadas de nuvem (fonte secundária, resumo da busca).
- https://www.digitalcombatsimulator.com/upload/medialibrary/4be/i4yclzs5ict5bkd1pe4bxrz0zqz1dffz/Volumetric_Weather_White_Paper.pdf — DCS: raymarch com reprojeção temporal (resumo da busca).
