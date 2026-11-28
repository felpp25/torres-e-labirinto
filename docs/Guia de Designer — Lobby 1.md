# Guia de Designer — Lobby 1

Nov 27, 2026 · @Nexos

Este guia junta em um só lugar tudo o que foi decidido para o Lobby 1 do Ascending Labyrinths: direção de arte, lore, lobby, NPCs, as duas torres, mobs, chefões, equipamentos, texturas e o fluxo de produção. Quando um documento antigo e este guia discordarem, **vale este guia**. A referência de base continua sendo a **Art Bible** do Filipe (`referencias/art-bible-lobby01.md`); onde o guia muda algo dela, está dito.

## Como usar

- **Filipe:** leia a seção de cada parte e responda as pendências da última seção.
- **Claude Code:** a seção de pipeline diz a ordem de trabalho; cada seção traz as medidas, cores e regras que não podem ser inventadas. Na dúvida, perguntar ao Filipe.
- Nomes marcados como *provisórios* ainda podem mudar pelo GDD.

## Decisões mais recentes

| Data | Decisão |
| --- | --- |
| 27/11 | **Estilo:** forma blocky e low poly + luz e sombra dramáticas e realistas de dark fantasy |
| 27/11 | **Paleta do Lobby 1:** roxo, verde, preto, metal e lava |
| 27/11 | **NPCs** mantêm as cores e artes próprias; a paleta nova não se aplica a eles |
| 27/11 | **Torre 2** vira ruína metalizada; mobs são esqueletos de metal; o chefão é um cavaleiro de armadura com espinhos |
| 27/11 | **Lasca-Viva** (mob da Torre 1): sem braços, bocarra; golpe é a **Cabeçada** |
| 27/11 | Malhas recebidas: Fornax, chefão da Torre 2, esqueleto de metal, Lasca-Viva, Kokuryū, Ariadne, Brokk e Tanu |
| 26/11 | Jogador usa o **próprio avatar**; peças do jogo vão por cima, com opção de mostrar ou esconder |
| 26/11 | **Raridade:** Comum, Incomum e Raro com a mesma skin; Épico com tema do Lobby; Lendário com tema do chefão; aura de raridade só na mochila |
| 26/11 | **Lendárias:** cada chefão dá a arma das 9 classes (36 armas no Lobby 1) |
| 26/11 | **Slots:** 4 de equipamento, 2 de acessório (Pulseira e Colar) e 1 de arma |
| 25/11 | **Torre 1:** 5 andares sorteados, grutas grandes, Portal da Dobra no fim de cada andar |

## 1. Direção de arte

**A forma é blocky e low poly; a luz é de dark fantasy realista.** O jogador lê formas simples de longe e sente um clima pesado de perto. Isso substitui a "anatomia realista" da Art Bible e mantém o resto dela (Dark Fantasy Sci-Fi, roxo como assinatura, foco em mobile).

### O que fica estilizado e o que fica realista

| Parte | Estilizado (blocky) | Realista (dark fantasy) |
| --- | --- | --- |
| Geometria | Volumes cúbicos e angulares, faces chapadas, bisel leve, silhuetas fortes | — |
| Personagens | Proporções de fantasia em blocos, juntas separadas | Como a luz bate: metal brilha, couro fosco, sombra nas dobras |
| Materiais | Poucos por peça, separação forte, sem ruído fotográfico | PBR: cor + normal + rugosidade + metal |
| Luz | — | Contraste alto, ambiente escuro, luz vinda de fontes do mundo, sombras longas |
| Atmosfera | — | Névoa, poeira no ar, raios de luz, bloom só nas fontes |

### Regras de forma

- **Identidade:** Blocky + Stylized Low Poly + Dark Fantasy + Angular Character Design. Nunca parecer asset 3D realista genérico na forma.
- **Formas-assinatura** (chifres, espinhos, cristais, placas pontudas, bordas serrilhadas) só quando o personagem já tem.
- **Pronto para jogo:** juntas separadas (ombro, cotovelo, punho, quadril, joelho, tornozelo), sem interseções entre partes móveis, A-pose para o rig.
- **Fidelidade à referência:** manter silhueta, proporções, cores e acessórios da imagem. Não inventar acessórios.

### Regras da luz

1. **Escuro é a base.** Quem ilumina são as fontes do mundo: cristais roxos, lava, Musgo-Lume, lanternas, o feixe do Coração do Abismo.
2. **Cada fonte tem cor:** cristal roxo, lava laranja, musgo verde.
3. **Contraste:** áreas de combate bem lidas; cantos e teto em sombra.
4. **Sombras só nas fontes principais** (desempenho).
5. **Luz de recorte** em inimigos e chefões para destacar a silhueta.
6. **Emissivo com moderação:** só lava, cristal, runas e olhos brilham.

### Valores iniciais no Studio

| Onde | Propriedade | Valor |
| --- | --- | --- |
| Lighting | Technology | Future (ShadowMap se pesar no celular) |
| Lighting | ClockTime | 0 |
| Lighting | Ambient / OutdoorAmbient | bem escuros, perto do Void Black (ponto de partida 24, 20, 34 / 18, 15, 28) |
| Lighting | EnvironmentDiffuseScale / SpecularScale | ligados, para o metal refletir |
| Atmosphere | Density / Color / Haze | \~0,4 / roxo-escuro / leve |
| ColorCorrection | Contrast / Saturation | +0,15 a +0,25 / levemente baixa |
| Bloom | Intensity / Size / Threshold | 0,8 / 24 / alto (só Neon e emissivo) |
| SunRays | — | só no feixe do Coração |
| Luzes | Shadows | só nas fontes principais de cada área |

### Paleta oficial do Lobby 1

**Predominantes: roxo, verde, preto, metal e lava.** Proporção no lobby: preto e pedra \~45% · roxo \~25% · metal \~12% · verde \~10% · lava \~8%.

| Grupo | Cor | Hex | Uso |
| --- | --- | --- | --- |
| Preto | Void Black | `#160D20` | Sombras, fundo, estruturas |
| Preto | Dark Stone | `#40364A` | Rocha, construções |
| Roxo | Dark Purple | `#35104F` | Identidade do ambiente |
| Roxo | Arcane Violet | `#8B36D6` | Cristais e energia |
| Roxo | Energy Purple | `#C18AFF` | Emissões, brilho de cristal |
| Roxo | Crystal | `#B9A7D1` | Reflexos e detalhes de cristal |
| Verde | Moss Deep | `#2E4A2A` | Musgo, raízes, pátina |
| Verde | Musgo-Lume | `#7BD66A` | Musgo que brilha, esporos |
| Metal | Gunmetal | `#252832` | Metais escuros, tecnologia |
| Metal | Silver | `#A5A5B0` | Equipamentos, bordas |
| Metal | Áuren envelhecido | `#8C7A4E` | Metal antigo de Áuren, só em detalhe |
| Lava | Magma Deep | `#7A1A08` | Borda fria da lava |
| Lava | Lava | `#FF5A1F` | Lava e rachaduras quentes |
| Lava | Brasa | `#FFA040` | Faíscas, núcleo quente |

- **Lava** cresce na Torre 1 e em Fornax; **verde** aparece como musgo no lobby e como pátina no metal da Torre 2.
- **Ciano da Mana** só pontual (Observador, Mana, nível máximo da Forja), menos de 2%.
- O **dourado vivo** saiu da paleta: vira Áuren envelhecido ou prata. **Exceção:** os NPCs mantêm as cores das artes deles.
- Imagens para o Tripo usam **fundo cinza liso e luz neutra**; a luz dramática fica no Studio.

### Regras inegociáveis da Art Bible

1. Preservar a identidade Dark Fantasy Sci-Fi.
2. Roxo é a assinatura do Lobby 01, sem dominar tudo.
3. Cenários em low poly otimizado.
4. Armas Comuns, Incomuns e Raras com a mesma skin-base.
5. Épicas com skin do Lobby 01, exclusiva por classe; Lendárias com skin do chefão, exclusiva por classe.
6. Nenhuma skin temática compartilhada entre classes.
7. A raridade não muda a classe que pode usar a arma.
8. Atributos e aparência independentes.
9. Desempenho mobile desde o início.
10. Nenhum asset entra sem validação de compatibilidade e procedência.

## 2. Lore — As Crônicas do Observador

**A energia que salvou Áuren também foi a causa de sua queda.** O cientista Nexos abriu sem querer uma conexão com uma realidade externa, tirou dela a Mana, criou a Fusão a Frio e, tentando ampliar o fenômeno, provocou a Ruptura que dobrou o mundo em labirintos. O que existe do outro lado nunca é explicado.

Roteiro completo das falas e cutscenes: [Lore — As Crônicas do Observador](https://claude.ai/artifact/JrXLuHXjJqrWK726PmMEJW).

### A cadeia de acontecimentos

1. **Nexos** estuda um átomo (não identificado) numa caixa lacrada. Um elétron some e reaparece: a **Anomalia Quântica**.
2. Por um instante o elétron cruza para uma realidade externa e abre uma **Microfenda**, microscópica e temporária.
3. Pela Microfenda entra **Energia Exógena**, que aqui se manifesta como **Mana**. A caixa fica mais pesada (cap. 4): Lavoisier não estava errado; o sistema é que não era fechado.
4. O **Efeito de Blindagem de Mana** reduz a barreira entre os núcleos e permite a **Fusão a Frio**. A Mana age como catalisadora, não como combustível.
5. **Era de Ouro** de Áuren: energia limpa para tecnologia, cura, água e exploração.
6. Ambicioso, Nexos constrói o **Ressonador**, que repete a Anomalia milhares de vezes por segundo, apesar dos alertas do Conselho.
7. A Microfenda sai do controle: a **Ruptura**. A realidade se dobra em labirintos, surgem criaturas, pessoas ganham **afinidades mágicas** e fica a **Fenda**.

**O Observador** estava perto do Ressonador, ficou fora do tempo e por isso aparece em todos os lobbys ao mesmo tempo. Em aberto: quem ele é de verdade e o quanto entende da Microfenda.

### Capítulos (um por labirinto vencido)

| Lobby | Labirinto | Capítulo |
| --- | --- | --- |
| 1 | 1 | 1 — A Cidade de Luz |
| 1 | 2 | 2 — O Segredo do Sol |
| 2 | 3 | 3 — O Sonho Impossível |
| 2 | 4 | 4 — A Caixa que Mentia |
| 3 | 5 | 5 — As Cordas do Universo |
| 3 | 6 | 6 — O Nascimento da Mana |
| 4 | 7 | 7 — A Era de Ouro |
| 4 | 8 | 8 — A Ambição de Nexos |
| 5 | 9 | 9 — A Ruptura |
| 5 | 10 | 10 — O Que Restou |

### Mana estável e instável

- **Estável** (pouca, controlada): fusão a frio, tecnologia, armazenada e conduzida em **cristais**.
- **Instável** (concentrada, sem controle): distorce o espaço-tempo, cria anomalias de gravidade e alarga a conexão. A diferença é de concentração e controle, não de tipo.

### Glossário

| Termo | No universo do jogo |
| --- | --- |
| Anomalia Quântica | O elétron que some e reaparece no experimento de Nexos |
| Microfenda | Conexão microscópica e temporária com a realidade externa |
| Energia Exógena | Energia que entra pela Microfenda |
| Mana | Como essa energia se manifesta aqui; interage com a matéria |
| Matéria Escura | Estrutura invisível que organiza o universo e afina as cordas. **Não** é a origem da Mana |
| Efeito de Blindagem de Mana | Mecanismo fictício que permite a fusão a frio |
| Ressonador | Máquina de Nexos que amplia a Microfenda |
| Ruptura | A catástrofe que dobrou a realidade em labirintos |
| Fenda | A cicatriz que ficou aberta depois da Ruptura |
| Afinidade mágica | Poder de quem foi tocado pela Mana (fogo, gelo, luz, como exemplos) |

### Cores fixas da lore

Mana = ciano · Matéria Escura = preto com estrelas · Fenda e Ressonador = roxo e ciano · Áuren = branco, dourado e luzes ciano · Nexos = branco e dourado, cristal de Mana no peito · Observador = manto, capuz, rosto em sombra, olhos de Mana.

### Em aberto na lore

- A Mana é reutilizável na fusão ou precisa ser reposta?
- Os cristais só armazenam Mana ou também a estabilizam?
- A Fenda fica aberta, pulsa ou alterna? (A Torre 1 já usa a ideia de que ela pulsa.)
- De onde vêm as criaturas?
- O quanto o Observador entende da Microfenda?

## 3. Lobby 1 — Abismo de Áuren

**Uma caverna gigantesca (\~600 × 600 studs) com as ruínas do salão de fundação de Áuren dentro**, no ponto mais fundo do mundo, iluminada por cristais roxos, lava e Musgo-Lume. É caverna primeiro, ruína depois (\~70% / \~30%), e grande de propósito: além das duas torres, tem áreas inteiras de roleplay.

Documento completo (mapa, imagens de referência e arte conceitual): [Lobby 1 — Abismo de Áuren (Design)](https://claude.ai/artifact/NDK5EXnJNXqHFcXtaMuuQt). Ele é anterior à paleta e à luz de 27/11.

### Decisões confirmadas

| Item | Decisão |
| --- | --- |
| Padrão dos lobbys | **A escalada:** cada lobby é uma camada mais alta da Áuren dobrada pela Ruptura |
| Torres | Torre 1 — **Caverna das Profundezas** · Torre 2 — **Ruínas Subterrâneas** (agora ruína metalizada) |
| O que é uma torre | Uma ruína com 5 andares; duas torres por lobby |
| Cristais roxos | Restos dos cristais onde Áuren guardava energia, tingidos pela Mana da Fenda, que escorre para baixo e se cristaliza no fundo |
| Loja | Uma forja em todo lobby; no Lobby 1, a **Forja de Cristal**, no Mercado das Raízes. No Lobby 2, a máquina **Ressonância** |
| Visual | Teto de rocha com estalactites, feixe entrando por um buraco natural, estalagmites, colunas de Áuren quebradas ou fundidas com a rocha; piso de Áuren só na avenida central |
| Estilo e cores | Forma blocky + luz dark fantasy; roxo, verde, preto, metal e lava (seção 1) |

### A escalada (Lobbys 2 a 5 ainda são sugestões)

| Lobby | Camada | Tema |
| --- | --- | --- |
| 1 | Profundezas | Abismo de Áuren (confirmado) |
| 2 | Subsolo | Laboratórios soterrados em cavernas de cristal |
| 3 | Superfície | Ruínas da cidade de Áuren tomadas pela natureza |
| 4 | Céu | Ilhas flutuantes e torres da Era de Ouro |
| 5 | Além do céu | A Fenda e o Ressonador, no espaço |

Molde de todo lobby: Ponto de Chegada · 2 torres (a 2ª trancada) · Palco do Observador · saída para cima (liga depois do chefão da 2ª torre) · Forja · Marco dos Recordes · áreas de roleplay. Regras: centro compacto e bordas grandes; a Fenda cresce a cada lobby; a luz aumenta na escalada; cada lobby tem uma cor de cristal dominante (L1 = roxo).

### Lore do lugar

- Subsolo de Áuren: o salão que sustentava a cidade, bairros de trabalhadores e os antigos **Poços de Calor** (energia do calor da terra, antes da Mana, que nunca bastou). Afundou na Ruptura; só a avenida central manteve o piso de Áuren.
- **Coração do Abismo:** era o grande cristal de reserva do salão; com a Mana da Fenda, virou o maior cristal do mundo. Fica sob o feixe de luz e pulsa.
- **Caverna das Profundezas** = os Poços de Calor mais fundos (problema do capítulo 1).
- **Ruínas Subterrâneas** = ruína metalizada (seção 7), gancho do capítulo 2.

### Zonas

| Zona | Onde | O que tem |
| --- | --- | --- |
| Círculo Rúnico da Chegada | Sul da nave | Spawn e volta das torres |
| Avenida das Colunas | Nave (\~70 × 220 studs) | Duas fileiras de 6 colunas, piso de Áuren molhado |
| Caverna das Profundezas | Oeste da nave | Entrada da Torre 1 |
| Ruínas Subterrâneas | Leste da nave | Entrada da Torre 2 (trancada até a Chave de Cristal) |
| Altar do Coração | Norte | Observador, cutscenes, **Feixe Ascendente** para o Lobby 2 |
| Marco dos Recordes | Ao lado do spawn | Ranking |
| Acampamento dos Exploradores | Sudoeste | Roleplay, quadro de avisos com mensagens prontas |
| Mercado das Raízes | Sudeste | **Forja de Cristal** (Brokk) e **Loja do Tanu** |
| Arquivo Soterrado | Noroeste | Lore colecionável (Tábuas dos Poceiros) |
| Lago Espelhado | Nordeste | Cascata, Poço de Calor, **Espelho do Lago** (escolha de aparência) |
| Galerias Altas | Saliências de rocha | Casas escavadas |
| Túnel dos Ecos | Atrás da cascata | Passagem secreta até o Arquivo |

Tempos a 16 studs/s: spawn → torres ≈ 6 s; spawn → altar ≈ 13 s; nada obrigatório a mais de 15 s.

**Estados (só no cliente de cada jogador):** Vigia do Sol de olhos fechados e runas apagadas até vencer a Torre 1; Feixe Ascendente fraco até vencer o chefão da Torre 2.

### Onde cada cor cresce

- **Lava:** Poços de Calor (Lago Espelhado), Forja do Brokk, entrada da Caverna das Profundezas.
- **Verde:** Raízes Anciãs, Mercado das Raízes, Musgo-Lume.
- **Roxo:** o centro (Coração do Abismo, Avenida das Colunas).
- **Metal:** entrada das Ruínas Subterrâneas, colunas e peças de Áuren.
- O perigo é marcado por **movimento** (luz que pulsa, faísca e treme), porque o roxo já domina.

### Props

- **De caverna:** Presas do Teto (estalactites), Gotas da Fenda (estalactites com ponta de cristal), Agulhas de Pedra (estalagmites), Rochedos Caídos, Colunas Engolidas.
- **Outros:** Colunas do Salão, Correntes-Candeia, Coração do Abismo, Anéis Rúnicos, Círculo Rúnico, Drusas da Fenda, Cristais Errantes, Veios da Fenda, Vigia do Sol, Estelas Solares, Lanternas e Braseiros de Áuren, Raízes Anciãs, Musgo-Lume, Poço de Calor, Casa partida de Áuren.

### Efeitos e som

- **Feixe Ascendente:** feixe de luz do buraco do teto até o Coração, com poeira.
- **Anéis Rúnicos** girando atrás do Coração; **Círculo Rúnico** acende quando alguém aparece.
- **Esporos-Lume** verdes subindo do musgo; faíscas roxas perto dos cristais.
- **Ronco das profundezas:** a cada 2–4 min, um ronco grave vem das Ruínas, o chão treme e o Coração pulsa. *Era o Sono de Kokuryū; depende de onde o Kokuryū ficar (seção 7).*

## 4. NPCs — Ariadne, Brokk e Tanu

**Três NPCs conduzem a missão "O Caminho de Cristal", que libera a Torre 2.** Eles mantêm as cores e artes próprias do Filipe (não seguem a paleta nova). As malhas já existem (seção 9).

Ordem da missão: **Tanu** (vender 2 peças, ganhar Gold) → **Brokk** (fortalecer uma peça até +3, \~700 Gold) → **Ariadne** (etapas da Torre 2: 200 mobs, vencer sem perder vida e 5 Fragmentos de Cristal; no fim ela forja a **Chave de Cristal**).

| NPC | Papel | Onde | Origem do nome | Cor |
| --- | --- | --- | --- | --- |
| **Ariadne** | A Guia | Avenida das Colunas, entre as duas torres (12, 0, 0) | Mitologia grega: o fio que tirou Teseu do Labirinto | Dourado claro |
| **Brokk** | O Ferreiro | Forja de Cristal, Mercado das Raízes | Mitologia nórdica: o anão que forjou o martelo de Thor | Laranja-brasa |
| **Tanu** | O Mercador | Loja do Tanu, Mercado das Raízes | Folclore japonês: tanuki, bicho da sorte nos negócios | Verde-lima |

### Ariadne, a Guia

Carrega o **Fio de Áuren**, um fio de ouro com Mana trançada. A Dobra rearranja a pedra, mas o fio guarda a forma e sempre leva de volta para fora. Para fazer a Chave de Cristal, ela amarra os 5 Fragmentos com o fio. Fala: *"A caverna muda. O fio não."*

- **Visual:** mulher jovem e esguia, \~5,5 studs; quíton creme e dourado claro, capa curta presa por um broche de sol, botas e braçadeiras de couro; trança castanho-escura com anéis; **carretel dourado** no quadril e voltas do fio brilhando no antebraço. Sem ciano.
- **Espera:** enrola o fio; de vez em quando o fio brilha e aponta para a Torre 2.
- **Efeito:** fio de luz dourada até a entrada da Torre 2 durante a missão.

### Brokk, o Ferreiro

Anão que chegou seguindo o calor dos Poços; descobriu que cristais roxos aquecidos deixam o metal mais forte. O cabo do martelo é uma escora de Áuren dos Poços, a mesma que aparece no corpo de Fornax. Fala: *"Cristal frio não aceita forma. Aquece, bate, repete."*

- **Visual:** baixo e muito largo, \~3,8 studs; barba enorme laranja-brasa trançada com contas que brilham; óculos de lentes de cristal roxo na testa; avental de couro com rebites e rachaduras de brasa, camisa carvão, manoplas com lascas de cristal, cinto com tenaz e bolsa, botas pesadas. Pele de tom normal.
- **Martelo:** modelo separado, preso na mão no Studio.
- **Espera:** martela na bigorna, faíscas laranja e roxas.
- **Cuidado:** visual próprio, para não lembrar o anão ferreiro de outro jogo famoso.

### Tanu, o Mercador

Tanuki viajante que desceu o abismo atrás de relíquias de Áuren. Dizem que dá sorte; ele diz que só é bom de conta. Fala: *"Tudo tem preço. Até a sorte, que eu vendo barato."*

- **Visual:** baixinho e redondo, \~4 studs com o chapéu; chapéu de palha cônico, **haori verde-lima** com moedinhas, faixa escura, sandálias de palha, rabo com anéis; livro-razão, bolsa de Gold e lanterna de papel.
- **Espera:** conta moedas e morde uma para ver se é de verdade.
- **Cuidado:** sem folha na cabeça e sem avental, para não lembrar o tanuki lojista de outro jogo famoso.

### No Studio

1. Malha → **Avatar Setup** (R15 com Humanoid) → animações de espera com `generate_animation` (até 10 s, em loop).
2. **Interação:** ProximityPrompt "Falar" + ícone flutuante (Ariadne: carretel · Brokk: bigorna · Tanu: moeda) e um "!" quando há etapa para entregar.
3. **Peças separadas:** martelo do Brokk, bigorna e Forja de Cristal, carretel e Chave de Cristal da Ariadne, balcão da Loja do Tanu (banca de raiz com toldo verde-lima).

## 5. Torre 1 — Caverna das Profundezas

**Cinco andares de cavernas sorteados a cada run, com grutas grandes ligadas por buracos na rocha e um teleportador no fim de cada andar.** Uma run dura cerca de 30–35 minutos. Apelido: *Os Poços de Calor*.

### Lore: por que a caverna muda

- A Torre 1 são os **Poços de Calor mais fundos**, cavados pelos **Poceiros** (trabalhadores de Áuren). Nunca bastou: é o problema do capítulo 1.
- Na Ruptura, os poços foram dobrados e empilhados. A Fenda ainda pulsa, e a cada pulso **a Dobra rearranja as pedras**: ninguém entra duas vezes na mesma caverna.
- **Subir é descer:** cada andar acima fica mais perto do fundo, onde a Mana se cristaliza. Por isso os andares de cima têm mais cristal e mais anomalia.
- Fala do Observador na entrada: *"A caverna nunca é a mesma duas vezes. A Fenda respira... e cada respiração dobra a pedra de outro jeito. Aqui, subir é descer."*

### Nomes (provisórios)

| Coisa | Nome |
| --- | --- |
| Sala de combate | **Gruta** ("Gruta 3/7") |
| Buraco de passagem | **Boca** |
| Selo que fecha a boca na luta | **Véu de Cristal** |
| Corredor curto | **Garganta** |
| Teleportador do fim do andar | **Portal da Dobra** |
| Sala de descanso | **Brasa de Áuren** |
| Corredor e sala secretos | **Vereda Oculta** e **Gruta Esquecida** |
| Colecionável de lore | **Tábuas dos Poceiros** (8, vão para o Arquivo Soterrado) |
| O fenômeno | **A Dobra** |

### Estrutura da run

| Andar | Sorteado de | Grutas no caminho | Ramos | Segredo | Elite |
| --- | --- | --- | --- | --- | --- |
| 1 | Rasos | 4–5 | 1 | 25% | não |
| 2 | Rasos | 5–6 | 1–2 | 40% | 1 em 2 |
| 3 | Fundos | 6–7 | 2 | 55% | sim |
| 4 | Fundos | 7–8 | 2–3 | 70% | sim, antes do Portal |
| 5 | Fixo: O Último Poço | Antecâmara + arena | — | 0% | chefão Fornax |

### Ambientes

| Ambiente | Tipo | Visual | Perigo | Destaque |
| --- | --- | --- | --- | --- |
| **Galerias de Musgo-Lume** | Raso | Musgo brilhante, raízes, esporos | Nenhum (andar de aprender) | Verde |
| **Veios da Fenda** | Raso | Veios roxos, Cristais Errantes flutuando | Cristal pulsa e solta faísca numa área marcada | Roxo |
| **Túneis dos Poceiros** | Raso | Escoras de Áuren, trilhos, carrinhos virados | Estalactites caem, sombra marcada antes | Metal |
| **Poços de Calor** | Fundo | Rocha avermelhada, canos rachados, vapor, **Ponte dos Poceiros** sobre lava | Gêiseres com aviso | Lava |
| **Cisternas Afogadas** | Fundo | Água rasa, cascatas | Correnteza nos canais | Ciano |
| **Garganta dos Ecos** | Fundo | Escuridão; cristais acendem quando atingidos | Mobs só aparecem de perto | Roxo apagado |
| **Ninho dos Cristais Errantes** | Fundo | Pedras e cristais flutuando | Gravidade baixa | Roxo |

MVP: Musgo-Lume e Veios da Fenda (rasos), Poços de Calor e Cisternas Afogadas (fundos). Os outros entram depois sem mexer no gerador.

### Tamanhos

Regra base: cada combatente tem um círculo livre de \~20 studs de raio. Avatar \~5 studs, velocidade 16 studs/s.

| Peça | Área útil (studs) | Teto | Mobs (4 jogadores) |
| --- | --- | --- | --- |
| Gruta de Entrada / Brasa | 80 × 80 | 40+ | 0 |
| Gruta P | 120 × 120 | 45–55 | 3–5 |
| Gruta M | 160 × 160 | 55–70 | 5–7 |
| Gruta Longa | 120 × 240 | 55–70 | 6–8 |
| Gruta G / Elite | 220 × 220 | 70–90 | 8–10 ou elite + 4 |
| Gruta do Portal | 160 × 160 | 55–70 | 5–7 |
| Gruta Esquecida | 80–100 | 40–50 | 0–3 |
| Arena do chefão | \~280 de diâmetro | 100+ | chefão |
| Boca | vão de 20 × 22 | — | — |
| Garganta | 20 × 24, de 24 a 64 de comprimento | — | — |
| Vereda Oculta | 14 × 16 | — | — |

- Chão da área útil plano; rampas até \~30°.
- **Faixa lisa de 8 studs** junto às paredes; pontas de rocha só acima de 10 studs.
- Obstáculos no máximo 15% do chão e a mais de 16 studs das bocas.
- Com menos de 4 jogadores, nunca menos de 3 mobs numa gruta de combate.
- Câmera: zoom máximo \~45 studs dentro da torre.

### Fluxo de uma gruta

1. A gruta acorda quando o primeiro jogador passa 12 studs da boca.
2. O **Véu de Cristal** fecha as bocas com todos dentro (ou depois de 8 s); quem ficou para trás é puxado para dentro.
3. Mobs surgem a pelo menos 30 studs da boca de entrada.
4. Morreu o último mob: os Véus se estilhaçam e as bocas abrem.
5. Na Gruta do Portal, o **Portal da Dobra** acende (círculo de runas de \~24 studs com cristais girando). Quem pisa espera numa coluna de luz ("2/4 no Portal"); com todos dentro, ou 20 s depois do primeiro, o grupo é teleportado junto.

### Segredos

No máximo 1 conjunto por andar (Vereda Oculta + Gruta Esquecida), nunca no caminho principal nem no andar 5. **Sempre duas pistas:** uma visual e uma de som ou partícula.

| Boca oculta | Ambiente | Como abre |
| --- | --- | --- |
| Parede Rachada | Todos | Alguns golpes; soa oco |
| Toca de Raiz | Musgo-Lume | Cortar as raízes |
| Cristal Adormecido | Veios da Fenda, Ninho | Acertar o cristal apagado |
| Escora Solta | Túneis dos Poceiros | Puxar a escora |
| Cortina d'Água | Cisternas | Atravessar a cascata |
| Pedras-Eco | Garganta dos Ecos | Pisar em pedras ao mesmo tempo |

A Gruta Esquecida pode ter: Tábua dos Poceiros, baú raro, mob raro, atalho ou cosmético.

### Tábuas dos Poceiros (exemplos)

- *"Cavamos mais trinta braças hoje. A rocha está morna, mas não quente. O Conselho diz que lá embaixo o calor não acaba. Lá embaixo é sempre mais embaixo."*
- *"Minha filha perguntou por que as luzes da cidade piscam à noite. Eu disse que é o coração de Áuren cansado. Não disse que somos nós, que não cavamos rápido o bastante."*
- *"Fecharam o Último Poço. Disseram que nem todo o calor da terra acenderia Áuren por um inverno. Deixei minha picareta lá dentro. Um dia alguém vai achar outro jeito."*

## 6. Torre 1 — Crias do Poço e o chefão Fornax

**Os mobs da Torre 1 são lascas do Fornax que ganharam vida; cada uma ensina um golpe do pai antes do andar 5.** Basalto escuro, rachaduras de lava e um único cristal roxo nas costas (o laranja domina; o roxo cresce só no chefão).

### Crias do Poço

Quando a Mana acordou a pedra do Último Poço, lascas menores também ganharam vida. A Dobra espalha essas lascas pelos poços de cima; elas vão atrás de qualquer coisa quente e viva. Fala do Observador: *"O poço é grande demais para sair. Então manda os filhos."*

| Mob | Tipo | Tamanho | Visual | Golpe | Ensina |
| --- | --- | --- | --- | --- | --- |
| **Lasca-Viva** (malha pronta) | Comum, em bando de 3–4 | 5–6 studs | Corpo redondo de basalto rachado, **sem braços**, pernas tocos, chifrinhos, **bocarra** acesa por dentro; cristal nas costas (peça separada) | **Cabeçada:** se encolhe, a frente e a boca acendem por \~0,5 s e ela se joga numa investida de \~8–10 studs; depois fica tonta \~0,8 s | Não ficar cercado; sair da linha de uma investida |
| **Pilão** | Comum, pesado | 9–10 studs | Braço direito enorme com punho cravejado de cristal | **Pilada:** esmaga o chão, onda de 10–12 studs; punho preso \~1,5 s | Punho de Basalto |
| **Gira-Brasa** | Comum, área | \~8 studs | Braços muito longos que arrastam brasa | **Pião de Brasa:** gira (raio \~10) e deixa anel de brasa; tonto \~1 s | Ler o chão que vai queimar |
| **Caldeirão** | Elite | 16–18 studs | Mini Fornax: Coração de Brasa, escora no ombro, dois cristais | **Pilada dupla** e **Veios Menores**; com metade da vida solta duas Lascas-Vivas | "Trailer" do chefão |

- **Ponto fraco nas costas:** o cristal recebe dano extra; ensina a rodear o inimigo.
- Aviso sempre visível antes do golpe; área máxima de mob comum: 16 studs.
- **Morte:** esfria (laranja → cinza), racha e o cristal estoura em faíscas roxas.
- Aparecem nos **Poços de Calor** (todas) e, poucas, nos **Túneis dos Poceiros** (Lasca-Viva e Pilão).
- Outros mobs sugeridos para a Torre 1, ainda sem aprovação: Asa-Lasca, Esporeiro, Cascudo-Brasa, Eco de Poceiro, Cristal Errante Vivo e a elite Broca de Áuren.

### Fornax, o Coração do Último Poço (chefão, malha pronta)

*Nome provisório ("fornax" = fornalha em latim).* Quando os Poceiros entenderam que o calor nunca bastaria, **fecharam o Último Poço**. Depois da Ruptura, a Mana escorreu até o fundo e se cristalizou dentro da rocha derretida: o calor que eles procuraram a vida inteira virou um corpo. Ele não é mau; é o poço tentando guardar o próprio calor. Fala do Observador: *"Eles cavaram procurando calor. No fundo, o calor aprendeu a andar."*

| Parte | Descrição |
| --- | --- |
| Silhueta | Golem de blocos alto e pesado, ombros largos, braços e punhos maiores que as pernas; \~35–45 studs |
| Pele | Placas de basalto quase preto, facetadas |
| Lava | Rachaduras laranja entre as placas, mais grossas nas juntas, mãos e peito |
| Cristal roxo | Aglomerados na cabeça, peito, antebraços, punhos, joelhos e pés (peças separadas; a malha atual não tem) |
| Núcleo | **Coração de Brasa** no peito: lava em volta de uma faixa de cristal roxo (ponto fraco) |
| Olhos | Laranja nas fases 1 e 2; roxos na fase 3 |
| Chifres | Curvos na cabeça (peça separada; a malha atual não tem) |
| Restos de Áuren | Escoras nos ombros e costas, canos com vapor e a **picareta** no ombro (peças separadas) |

**Arena — O Último Poço:** círculo de \~280 studs, teto de 100+, chão com veios de magma e **Plataformas dos Poceiros** nas bordas (abrigo da ultimate). Ele começa dormindo, encaixado na parede, e acorda quando o grupo cruza o centro.

| Golpe | O que faz | Aviso | Como escapar |
| --- | --- | --- | --- |
| **Punho de Basalto** | Esmaga o chão; onda em cone. Fase 2+: dois socos | O braço sobe e as rachaduras acendem | Sair do cone |
| **Veios Despertos** | Pisão; linhas de magma correm pelos veios em raios | Os veios brilham e chiam antes | Ficar entre as linhas ou pular |
| **Pedra do Poço** | Arranca um bloco e arremessa no jogador mais distante; o buraco vira poça de magma | Círculo marca onde cai | Sair do círculo |
| **Erupção do Último Poço** (ultimate) | O chão inteiro vira magma por alguns segundos | Rugido, tremor, chão avermelhando das bordas | Subir nas Plataformas dos Poceiros |

Depois da ultimate, a casca racha, ele ajoelha e o **Coração de Brasa fica exposto** (janela de dano).

| Fase | O que muda |
| --- | --- |
| 1 | Golpes 1, 2 e 3 |
| Transição | Ultimate; caem placas de basalto (opcional: viram Lascas-Vivas) |
| 2 | Mais magma, soco duplo, veios acesos por mais tempo, cristais crescem |
| Transição | Ultimate; cai mais casca |
| 3 (fúria) | Núcleo e olhos **roxos**; cristais cobrem boa parte do corpo; emenda dois golpes |

Ao ser derrotado, a **Picareta do Último Poço** cai na arena como troféu, e o Observador diz: *"Alguém achou outro jeito."*

## 7. Torre 2 — Ruínas Subterrâneas (ruína metalizada)

**A Torre 2 é uma ruína metalizada (decisão de 27/11): os mobs são esqueletos de metal e o chefão é um cavaleiro de armadura com espinhos.** Ela fica trancada até o jogador terminar "O Caminho de Cristal" com a Ariadne (seção 4). O desenho detalhado dos andares ainda não foi feito.

### Lore (proposta)

As Ruínas Subterrâneas eram o antigo observatório de Áuren que estudava o Sol, com o monolíto do **Vigia do Sol** à entrada (gancho do capítulo 2, *O Segredo do Sol*). O lugar era guardado por **autômatos de Áuren**, armações de metal. A Ruptura derreteu o que era "carne de máquina" e deixou só o esqueleto; a Mana religou as armações. O cavaleiro era o guardião principal e comanda as ossadas.

### Visual

- **Materiais:** metal escuro (Gunmetal), prata gasta nas bordas, **pátina verde** (azinhavre) nas frestas, detalhes em Áuren envelhecido, pedra escura da ruína.
- **Brilho:** olhos e núcleos em **roxo** (a Mana que religou as máquinas).
- O verde da paleta aparece aqui como pátina do metal velho, não como musgo.

### Mob: esqueleto de metal (malha pronta, nome a definir)

- Esqueleto humanoide de \~5,5 studs, ossos de metal escuro com bordas de prata, juntas com pinos de Áuren envelhecido, pátina verde nas frestas, **olhos roxos**; opcional um cristal roxo pequeno entre as costelas.
- Na morte, o brilho dos olhos apaga (a Mana sai) antes de desmontar.
- Variações baratas sem malha nova: ferrugem no lugar da pátina, olhos de outra cor para a elite, peças de armadura soltas.

### Chefão: o cavaleiro (malha pronta, nome a definir)

- Cavaleiro de armadura pesada, \~28–35 studs (a definir no blockout): coroa e ombreiras cheias de **espinhos**, **peitoral em forma de caixa torácica** (eco dos esqueletos), saia de placas, capa rasgada e uma **espada nas costas**.
- Armadura Gunmetal quase preta, costelas e pontas dos espinhos em prata, visor preto com **olhos roxos**, fresta entre as costelas com roxo fraco, espada com uma veia de cristal roxo.
- Moveset, fases e arena: **ainda não desenhados**.

### Kokuryū, o Dragão do Abismo (papel em aberto)

O Kokuryū era o chefão da Torre 2; com o cavaleiro no lugar, **o papel dele precisa ser definido** (seção 11). A malha existe e o design continua válido:

- Dragão oriental serpenteante: escamas violeta e roxo-escuro, barriga e bordas pretas, **chamas roxas** nas costas, olhos violeta, coberto de musgo e samambaias. O musgo mostra que ele dormiu séculos no fundo do abismo antes de a Fenda despertá-lo.
- Golpes desenhados: **Chicote Abissal** (cauda em arco), **Avanço Sísmico** (investida que deixa rastro de fogo roxo), **Chuva do Abismo** (pedras com círculos no chão, que viram cobertura) e a ultimate **Baforada Cintilante** (sopro azul, roxo e verde que varre a arena; depois ele fica cansado).
- Três fases, com a ultimate nas transições; na fúria, o musgo queima em roxo.
- Rig no Blender (coluna com muitos ossos); a pose esticada da malha resolve o problema do rig da arte enrolada.

## 8. Equipamentos, armas e raridades

**O jogador usa o próprio avatar e as peças do jogo vão por cima; o Lobby 1 tem 36 armas (9 classes × base, épica e duas lendárias).** Nomes de armas e slots são provisórios: os oficiais estão no GDD.

### Avatar do jogador (verificado na documentação do Roblox, 26/11)

- O Roblox permite nativamente manter o avatar e prender peças do jogo como **Accessory rígido** (armas como **Tool**), sem publicar no Marketplace.
- **StarterCharacter** (personagem igual para todos) foi descartado: tiraria o avatar do jogador.
- **Avatar Settings:** preset **Consistent Gameplay** (mesma altura e colisor para todos), **R15 Only**, Accessory Scale **Custom Limit → Scale**, som de acessório desligado, roupas e acessórios em Player Choice.
- **Espelho do Lago** (no Lago Espelhado): o jogador escolhe **Meu Avatar** (peças valem, mas não aparecem) ou **Equipamento de Áuren** (peças aparecem). A arma aparece sempre. Opção extra: *Ocultar elmo*. Lore: *"O lago devolve o que você é. A forja, o que você carrega."*
- **Limites:** peça rígida segue a posição do corpo, não o formato; com o visual ligado, o script esconde só os acessórios do jogador no mesmo lugar (chapéu sob o elmo). Armadura que deforma junto com o corpo e capa com física ficam para depois.

### Slots

| Tipo | Slot | Aparece no personagem |
| --- | --- | --- |
| Equipamento | Elmo | Sim |
| Equipamento | Peitoral (com ombreiras) | Sim |
| Equipamento | Calças / Grevas *(proposta; as luvas brigariam com a arma do Lutador)* | Sim |
| Equipamento | Botas | Sim |
| Acessório | Pulseira | Não, só na mochila |
| Acessório | Colar | Não, só na mochila |
| Arma | Arma da classe | Sempre |

### Raridade e skins (regra do Filipe e da Art Bible)

| Raridade | Skin da arma | Aura (só na mochila) |
| --- | --- | --- |
| Comum | Base da classe | Branca, fraca |
| Incomum | Base da classe | Verde |
| Raro | Base da classe | Azul, pulso lento |
| Épico | Temática do Lobby, exclusiva da classe | Roxa, com partículas |
| Lendário | Temática do chefão, exclusiva da classe | Vermelha, pulso forte e faíscas |

- Toda arma é exclusiva da classe; nenhuma skin temática é compartilhada.
- Na partida, Comum, Incomum e Raro são idênticas; épicas e lendárias se diferenciam pela própria skin, não por aura.
- **Cada chefão dá a lendária das 9 classes** (decisão de 26/11).
- Skin base proposta como a mesma em todos os lobbys.

### Armas do Lobby 1 (visual proposto, nomes provisórios)

| Classe | Base (Comum a Raro) | Épica — Abismo | Lendária — Fornax | Lendária — chefão da Torre 2 |
| --- | --- | --- | --- | --- |
| Mago (Orbe) | Quartzo numa gaiola de bronze | Mini Coração do Abismo num anel rúnico | Coração de Brasa com placas orbitando | *A redesenhar* |
| Bruxo (Varinha) | Raiz retorcida com lasca de pedra | Gota da Fenda (estalactite com cristal) | Cano de Áuren rachado em brasa | *A redesenhar* |
| Soldado (Submetralhadora) | Metal cinza, célula de cristal opaca | Corpo de Áuren, célula de drusa roxa | Basalto em brasa, solta vapor | *A redesenhar* |
| Engenheiro (Espingarda) | Cano quadrado, tubo de cobre | Canos de Coluna de Áuren | Cano em boca de fornalha, cone de magma | *A redesenhar* |
| Arqueiro (Arco) | Madeira e couro | Braços de drusa roxa | Basalto com escoras, corda de magma | *A redesenhar* |
| Assassino (Adaga) | Ferro e couro preto | Lâmina de cristal roxo | O chifre curvo do golem | *A redesenhar* |
| Lutador (Luvas de Combate) | Couro e ferro nos nós | Nós de cristal roxo | Punhos de Basalto | *A redesenhar* |
| Curandeiro (Talismã) | Disco de pedra com sol | Mini Círculo Rúnico | Medalhão com brasa viva | *A redesenhar* |
| Guerreiro (Espada Média) | Ferro em blocos | Fio de cristal, guarda de coluna | Guarda de chifres, Coração de Brasa | *A redesenhar* |

- As 9 lendárias de **Kokuryū** já desenhadas (presa curva, arco-dragão, olho, pérola, garra...) ficam guardadas até decidir o papel dele. Se o cavaleiro levar as lendárias da Torre 2, elas serão redesenhadas no tema de metal.
- **Armas de fogo** são tecnologia de Áuren: célula de cristal no lugar do pente, disparo de lascas ou rajadas de Mana, nada realista.
- **Pegadas:** Orbe e Talismã flutuam; Luvas são duas peças, uma em cada mão; Arco na mão esquerda; Submetralhadora e Espingarda com animação de duas mãos.
- **Triângulos:** base ≤ 1.500 · épica ≤ 2.500 · lendária ≤ 3.000.

### Classes avançadas (fora do Lobby 1)

| Classe | Arma | Par provável (a confirmar) |
| --- | --- | --- |
| Arcanista | Grimório | Mago |
| Necromante | Foice | Bruxo |
| Pistoleiro | Pistolas Duplas | Soldado |
| Ciborgue | Rifle de Energia | Engenheiro |
| Caçador | Tomahawk | Arqueiro |
| Ninja | Katana | Assassino |
| Monge | Manoplas | Lutador |
| Sacerdote | Pergaminho | Curandeiro |
| Paladino | Espada e Escudo | Guerreiro |
| Berserker | Machado Grande | Guerreiro |

### Equipamentos e acessórios (proposta)

Se a mesma regra das armas valer para os equipamentos: **Kit do Explorador** (base) · **Vestes do Abismo** (épico) · **Relíquias de Fornax** e um conjunto do chefão da Torre 2 (lendários). Peças \~0,15–0,25 stud maiores que o corpo blocky (casca).

**Marcas da Forja** (fortalecimento do Brokk), proposta: +1–3 brasa · +4–6 cristal · +7–9 Áuren · +10 Mana. Em aberto se aparecem na partida ou só na mochila.

### No Studio

- Pastas da Art Bible: `Assets/Weapons/<Class>/` com `Base`, `Epic_Lobby01`, `Legendary_Fornax`, `Legendary_<chefão da Torre 2>`; `Assets/Equipment/Armor/` e `Assets/Equipment/Accessories/`.
- O item guarda `Classe`, `Raridade`, `Skin` e atributos; a escolha da skin fica numa configuração central.
- Aura na mochila com `UIStroke` + `UIGradient`; nenhum efeito de raridade no personagem.
- Arma de outra classe aparece com cadeado e "Exclusivo do \<Classe>".

## 9. Texturas das malhas

**As 8 malhas do Tripo estão dentro do orçamento de triângulos, mas 7 delas não têm UV: abrir o UV no Blender é o primeiro passo.** Todas vieram com 1 unidade de altura e sem rig.

### As malhas recebidas (27/11)

| # | Arquivo | O que é | Triângulos | UV | Altura alvo |
| --- | --- | --- | --- | --- | --- |
| 1 | `13152dbc…` | Mob da Torre 2 — esqueleto de metal | 4.718 | Não | \~5,5 studs |
| 2 | `785f3957…` | Chefão da Torre 2 — cavaleiro | 5.164 | Não | \~28–35 studs |
| 3 | `7af4a977…` | Chefão da Torre 1 — Fornax | 10.664 | Sim (do Tripo) | \~35–45 studs |
| 4 | `8624c92b…` | NPC — Ariadne | 5.032 | Não | \~5,5 studs |
| 5 | `c5f0dcc3…` | Kokuryū | 4.923 | Não | comprimento a definir (120–160?) |
| 6 | `de444ac4…` | NPC — Tanu | 4.831 | Não | \~4 studs |
| 7 | `f1d40ba8…` | NPC — Brokk | 5.174 | Não | \~3,8 studs |
| 8 | `f2c1f267…` | Mob da Torre 1 — Lasca-Viva | 5.222 | Não | \~5–6 studs |

- A malha 3 veio com uma textura de pedra genérica de **4096 × 4096**. O Roblox aceita no máximo **1024 × 1024**: reduzir e usar só como base da pedra.
- Fornax tem 10.664 triângulos: aceitar ou passar um Decimate leve até \~10.000.

### Regras de textura

1. **A cor não leva luz.** Nada de sombra ou brilho pintado; só um AO leve nas frestas.
2. **Poucas zonas, bem separadas** (3–6 materiais por malha).
3. **Sem ruído fotográfico:** variação suave, nunca granulado.
4. **PBR completo:** ColorMap, NormalMap, RoughnessMap e MetalnessMap.
5. **O que brilha vai no Emissive Mask** (cinza: preto não brilha, branco brilha); a cor do brilho vem do `EmissiveTint`.
6. **Bordas gastas** nos blocos, para a luz de recorte destacar a forma.
7. **Resolução:** chefões e NPCs 1024; mobs 512 (1024 se aparecerem de perto).

### Valores de material

| Material | Cor base | Rugosidade | Metal | Brilha |
| --- | --- | --- | --- | --- |
| Basalto / pedra | `#160D20` → `#40364A` | 0,85–0,95 | 0 | — |
| Lava | `#FF5A1F` (núcleo `#FFA040`, borda `#7A1A08`) | 0,6 | 0 | Sim, laranja |
| Cristal roxo | `#8B36D6` (brilho `#C18AFF`) | 0,15–0,25 | 0 | Sim, roxo |
| Gunmetal | `#252832` | 0,4–0,5 | 1 | — |
| Prata | `#A5A5B0` | 0,25–0,35 | 1 | — |
| Áuren envelhecido | `#8C7A4E` | 0,45 | 1 | — |
| Pátina verde | `#2E4A2A` → `#4F7A55` | 0,7 | 0,3 | — |
| Musgo | `#2E4A2A` (Musgo-Lume `#7BD66A`) | 0,9 | 0 | Só o Musgo-Lume |

### Por malha

| Malha | Zonas principais | O que brilha | Tint e notas |
| --- | --- | --- | --- |
| **Fornax** | Placas de basalto (reaproveitar a pedra do Blender, tirando o azul); bordas lascadas | Lava nas frestas entre os blocos, Coração de Brasa, olhos, punhos | Laranja `#FF7A30` nas fases 1–2; o script troca para roxo `#C18AFF` na fase 3. Chifres, cristais, escoras, canos e picareta são peças separadas |
| **Cavaleiro (Torre 2)** | Armadura Gunmetal; costelas e pontas dos espinhos em prata; capa rasgada roxo-escura; pátina verde nas juntas; fivelas de Áuren | Olhos, fresta das costelas (fraco), veia da espada | Roxo `#C18AFF`, força \~1,5–3 |
| **Esqueleto de metal** | Ossos Gunmetal com bordas de prata; pinos de Áuren nas juntas; pátina nas frestas | Olhos (e cristal no peito, opcional) | Roxo; apaga na morte |
| **Lasca-Viva** | Casca de basalto; dentes mais claros; chifrinhos e pés sem lava | Rachaduras da casca e o interior da boca (o mais forte) | Laranja; a frente e a boca acendem forte antes da Cabeçada. Cristal das costas é peça separada |
| **Kokuryū** | Escamas violeta e roxo-escuro; barriga e bordas pretas; manchas grandes de musgo | Chamas roxas nas pontas dos espinhos, olhos, um pouco de Musgo-Lume | Roxo. Corpo longo: esticar as ilhas de UV; se 1024 ficar pouco, dividir em cabeça + corpo |
| **Ariadne** | Cores da arte dela: pele, trança, quíton, capa, couro, carretel, broche | O fio no antebraço e no carretel | Dourado da arte |
| **Brokk** | Cores da arte dele: barba laranja-brasa, óculos de cristal, avental com rebites, manoplas | Contas da barba, rachaduras do avental, lentes | Laranja e roxo da arte |
| **Tanu** | Cores da arte dele: pelo, chapéu de palha, haori, faixa, bolsa, livro, rabo | Lanterna de papel (fraco) | Quente |

### Fluxo

**No Blender:** importar o GLB → escalar para a altura alvo e aplicar transformações → *Merge by Distance* e recalcular normais → *Smart UV Project* (66°, margem 0,02) → um material por zona → Principled BSDF com os valores acima, variação suave e bordas gastas → **bake** (Cycles) de Base Color, Roughness, Metallic, Normal e Emission em cinza → PNG 1024 ou 512.

**No Studio:** importar → `SurfaceAppearance` com os cinco mapas (`EmissiveMaskContent`, `EmissiveStrength`, `EmissiveTint`) → rig (Avatar Setup R15 nos humanoides; Blender no Kokuryū e talvez na Lasca-Viva, que não tem braços) → testar na luz do jogo em PC e celular.

**Aceite:** cada mob e chefão reconhecível só pela silhueta e pelo brilho; lava e cristal brilham sem estourar em branco; metal reflete as fontes; nenhuma textura acima de 1024.

## 10. Pipeline de produção e orientações para o Claude Code

**O Studio com MCP é o centro de tudo; Tripo gera as malhas, o Blender ajusta e textura, e o Claude Code coordena.** Trabalhar uma fase por vez; no fim de cada fase, captura de tela, comparação com as referências e OK do Filipe.

### Ferramentas

| Ferramenta | Papel |
| --- | --- |
| **Roblox Studio + MCP** | Terrain, Parts, iluminação, animações (`generate_animation`, até 10 s), malhas simples (`generate_mesh`), código (`execute_luau`), testes e capturas |
| **Tripo** | Malhas das peças principais, personagens e monstros. O plano grátis é **não comercial**: para o jogo publicado, plano pago |
| **Blender + MCP** | Escala, Decimate, pivô, UV, textura (bake), rig de chefões com formato estranho |
| **Blockbench** | Opcional, grátis: armas e peças base em blocos |
| **Accessory Fitting Tool** (Studio) | Transformar peças em Accessory rígido e testar em vários corpos |
| **Creator Store** | Recursos prontos de cenário, sempre validando procedência |

Conexão do Studio: Assistant → configurações → MCP Servers → *Enable Studio as MCP server* → Quick connect. Blender: servidor `mcp-for-blender` + addon "Interface: Blender MCP". **Nunca** escrever a chave de API do Tripo em arquivos.

### Orçamentos e escala

| Peça | Triângulos |
| --- | --- |
| Peças principais e chefões | ≤ 10.000 |
| NPCs e mobs | ≤ 8.000 |
| Módulos de cenário | ≤ 3.000 |
| Props e armas lendárias | ≤ 2.000–3.000 |
| Formações repetidas | ≤ 1.000–1.500 |

- Teto do Roblox por malha: \~20 mil triângulos; texturas até 1024.
- Malhas de IA saem em metros ou normalizadas; o Roblox usa studs (avatar \~5 studs). Corrigir a escala antes de importar; export do Blender em FBX com Scale 0,01.

### Divisão do cenário

- **A caverna** (paredes, teto, chão, rochedos grandes): **Terrain** (Rock, Slate, Basalt). Não fazer como malha.
- **Formações repetidas** (estalactites, estalagmites, pedras): gerador do Studio primeiro, Tripo se não servir; 3–4 variações espalhadas por semente com escala 0,6–1,6×.
- **Peças principais** (Coração do Abismo, Vigia do Sol, Colunas Engolidas, Forja de Cristal, Portal da Dobra, Ponte dos Poceiros): Tripo → Blender → Studio.
- **Formas geométricas** (degraus, pisos, bases): Parts.
- **Efeitos** (feixes, anéis, brilho): Beam, ParticleEmitter, Neon e Emissive Mask.

### Fases do Lobby 1

1. **Ferramentas:** conferir os MCPs conectados.
2. **Blockout com Parts:** nave de \~70 × 220, duas fileiras de 6 colunas (80–100 de altura), spawn ao sul, altar ao norte, torres no meio, áreas de roleplay de 120–150 studs.
3. **Caverna em Terrain:** teto de 120–150 studs, buraco no teto sobre o Coração, piso de Áuren só na avenida, Lago Espelhado com cascata.
4. **Luz e atmosfera:** valores da seção 1.
5. **Formações de rocha:** Presas do Teto, Gotas da Fenda, Agulhas de Pedra, Rochedos Caídos.
6. **Peças principais e props de roleplay.**
7. **Roleplay:** assentos, lanternas que acendem, portas, quadro de avisos só com mensagens prontas, Túnel dos Ecos.
8. **Efeitos e estados por jogador** (com flag de teste).
9. **Desempenho:** StreamingEnabled, PointLights só nas fontes principais, teste no emulador de celular.

### Fases da Torre 1

1. **Levantar o que existe:** o labirinto atual, mobs e portas. **Não apagar nada;** a Torre 1 nova vai numa pasta nova.
2. **Blockout das formas** em `ServerStorage/Torre1/Formas`, com Parts invisíveis de "vazio", Attachments `Boca_N/L/S/O`, tampas, pontos `Mob_n` e `Perigo_n`. Testar uma Gruta P ao lado de uma sala atual.
3. **Gerador do andar (Luau):** semente por run (`Random.new`), grade de 7 × 7 células de 224 studs, caminho principal, ramos, encaixe com rotação, validação (senão semente + 1), mapa de debug no Output. Testar 20 sementes.
4. **Caverna em Terrain:** preencher rocha e escavar os vazios (`FillBlock`/`FillBall` em Air); medir o tempo (mais de \~5 s: escavar por partes).
5. **Fluxo da gruta e Portal da Dobra:** Véu de Cristal, mobs, teleporte em grupo, letreiro do andar, zona de dano da lava.
6. **Segredos** e Tábuas dos Poceiros no DataStore.
7. **Os 4 ambientes do MVP** com seus pacotes de luz, Terrain e perigos.
8. **Formações e peças principais** (Cristais Errantes, Drusas, Raízes, Pedras de Lava, Portal, Ponte, Escoras, Baú do Poceiro).
9. **Efeitos:** Véu (cresce em 0,5 s, quebra com lascas), Portal (runas acendem, feixe), avisos de perigo, pistas de segredo.
10. **Desempenho:** um andar carregado por vez; capturas finais de cada ambiente.

### Animações a fazer

- **Jogador:** idle, andar, correr, pular, cair, conjurar Mana, levar dano, morrer, renascer.
- **NPCs:** espera de cada um (seção 4).
- **Mobs:** surgir, idle, andar, golpe, tonto, morte.
- **Chefões:** acordar, idle, golpes, ultimate, janela exposta, troca de fase, morte.
- **Observador e cutscenes** dos capítulos.

### Regras para o Claude Code

- Não inventar o que estiver marcado como pendente: perguntar ao Filipe.
- Nenhum asset entra sem validar compatibilidade e procedência.
- Valores de luz, dano e quantidades são iniciais: deixar tudo em tabelas de configuração.

## 11. Pendências e referências

**A decisão que mais trava o resto é o papel do Kokuryū**, porque define o chefão da Torre 2, as lendárias dela e o ronco do lobby.

### Decisões do Filipe

- [ ] **Kokuryū:** chefão de outro lugar, chefão secreto do Lobby 1 ou fora do jogo por enquanto?
- [ ] **Lendárias da Torre 2:** ficam com o Kokuryū ou passam para o cavaleiro (redesenho no tema de metal)?
- [ ] Nomes do esqueleto de metal e do cavaleiro (GDD).
- [ ] Trazer o **GDD**: nomes oficiais das armas, dos 4 slots e a seção de raridades.
- [ ] Assassino usa uma ou duas adagas?
- [ ] Pulseira e Colar sem visual no personagem?
- [ ] Skin base igual em todos os lobbys?
- [ ] A regra de skins vale também para os equipamentos?
- [ ] Marcas da Forja na partida ou só na mochila?
- [ ] Confirmar os pares de classes base e avançadas.
- [ ] Nomes provisórios: Fornax, termos da Torre 1, Crias do Poço, lore das propostas.
- [ ] Roteiro da primeira fala do Observador.
- [ ] Lascas-Vivas na luta do Fornax (troca de fase)?
- [ ] Mobs extras da Torre 1 (Asa-Lasca, Esporeiro, Cascudo-Brasa, Eco de Poceiro, Broca de Áuren)?

### Produção

- [ ] Design dos andares, moveset e arena do chefão da Torre 2.
- [ ] Malhas do Pilão, Gira-Brasa e Caldeirão.
- [ ] Peças separadas do Fornax (chifres, cristais, escoras, canos, picareta) e cristal da Lasca-Viva.
- [ ] Alturas finais do cavaleiro e do Kokuryū no blockout.
- [ ] Primeiro teste de luz no Studio (lobby + uma Gruta P), em PC e celular.
- [ ] Referências 2D das armas: uma prancha por linha (Base, Abismo, Fornax, Torre 2).
- [ ] Atualizar o documento completo do lobby com a paleta e a luz novas.
- [ ] Balanceamento: vida, dano, recompensas, preços, custos da Forja, drop rate.

### Documentos de origem (projeto Ascending Labyrinths)

| Documento | Assunto |
| --- | --- |
| `referencias/art-bible-lobby01.md` | Art Bible do Filipe |
| `claude/estilo-arte-mestre-roblox-blocky.md` | Estilo, luz e paleta |
| `claude/lobby1-abismo-de-auren.md` | Lobby 1 |
| `claude/npcs-lobby1-ariadne-brokk-tanu.md` | NPCs |
| `claude/torre1-caverna-das-profundezas.md` | Torre 1 |
| `claude/mobs-torre1-crias-do-poco.md` | Crias do Poço |
| `claude/chefao-torre1-golem-ultimo-poco.md` | Fornax |
| `claude/chefao-lobby1-torre2-dragao.md` | Kokuryū |
| `claude/equipamentos-armas-lobby1.md` | Equipamentos e armas |
| `claude/texturas-malhas-lobby1.md` | Texturas |
| `claude/pipeline-animacoes-e-efeitos.md` | Pipeline |
| `claude/briefing-claude-code-lobby1.md` e `claude/briefing-claude-code-torre1.md` | Briefings de construção |
| `claude/lore-cronicas-do-observador.md` e `claude/lore-anomalia-mana-fusao-a-frio.md` | Lore |

### Fontes externas

- [Avatar Settings (Roblox)](https://create.roblox.com/docs/studio/avatar-settings)
- [Character appearance (Roblox)](https://create.roblox.com/docs/characters/appearance)
- [Upgraded HumanoidDescription API (DevForum)](https://devforum.roblox.com/t/upgraded-humanoiddescription-api/3105706)
- [Accessory Fitting Tool (Roblox)](https://create.roblox.com/docs/art/accessories/accessory-fitting-tool)
- [SurfaceAppearance e Emissive Mask (Roblox)](https://create.roblox.com/docs/art/modeling/surface-appearance)
- [Emissive Masks liberados (DevForum)](https://devforum.roblox.com/t/emissive-masks-are-now-live-for-published-experiences/4357705)
- [Blockbench](https://www.blockbench.net)
- [Tripo, plano grátis](https://www.tripo3d.ai/getting-started/best-free-ai-3d-model-generator-beginners-2026-3)
