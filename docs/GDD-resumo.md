# Ascending Labyrinths — Resumo do GDD

> Resumo do documento de design do projeto. Consulte antes de qualquer decisão de gameplay.
> Se algo não estiver aqui (ou estiver ambíguo), pergunte em vez de inventar.

## Progressão global e torres

- **Nível, atributos, XP e Gold são GLOBAIS** (da conta, acumulam entre runs; salvos em DataStore no jogo final).
- **Cada torre (run) exige um nível mínimo** para entrar (ex.: Torre 1 livre, Torre 2 a partir do nível 10).
- **XP, níveis e Gold ganhos NUNCA se perdem**: nem no game over, nem saindo da run por conta própria.
  O que se perde no game over é a tentativa (a torre recomeça do andar 1) e o prêmio do boss.
- **Recompensas: mobs dão pouco, o boss dá o grosso** (XP, Gold e drops). Meta a definir quando o boss existir
  (ex.: ~30% do XP da run nos mobs e ~70% no boss). Evita farm de mobs e faz do boss o objetivo da run.
  *Protótipo:* mobs 8 XP e 1-3 Gold; boss 1500 XP e 300 Gold por jogador. Na Torre 1 o XP é 1/4 disso (mob 2,
  Fornax 375; playtest de 28/11/2026): a 1ª run solo leva ao nível 6 e o 10 vem em ~4 runs (GDD > Andares).
- **Salvamento (DataStore):** uma chave por jogador com **vários personagens** por conta (slots); cada personagem
  tem classe, nível, XP, atributos, pontos livres e os 7 slots de equipamento. O **Gold** e o **baú de
  equipamentos** (50 espaços) são da **CONTA**, compartilhados por todos os personagens:
  o jogador troca de personagem no lobby para atender o grupo (ex.: o time precisa de um curandeiro) sem recomeçar
  a economia. A **run em andamento não é salva** (sair no
  meio da torre = run nova ao voltar; o que foi ganho fica). Salva ao sair, ao fechar o servidor, a cada 2 min e
  ao concluir uma torre. Trava de sessão evita perder dados ao trocar de servidor.
  *Protótipo:* 1 personagem (Lutador) criado automaticamente; a escolha de personagem vem com o lobby.
- *Protótipo:* uma torre só e sem exigência de nível. Teto de nível 10 (vai subir quando houver mais torres).

## Vidas

- **3 vidas do GRUPO por run.** Morrer com aliado vivo não gasta vida (espera o checkpoint).
  **Wipe** (todos mortos) gasta 1 vida e recomeça o andar atual.
- **Sem vidas: game over**: a torre recomeça do andar 1 com labirinto novo (XP e Gold ficam, ver acima).
- **Vida extra comprada** (Developer Product, no futuro): com limite por run (ex.: 1), para não virar
  "pague para não perder" perto do boss. O Coração continua como alternativa grátis.
- **Coração:** item raro dropado por mobs, devolve 1 vida (máximo 3). Chance base **0,1% por mob**, multiplicada
  pela Sorte (regra de achados raros: Sorte 50 = 0,2%, Sorte 100 = 0,3%).

## Visão geral

- **Jogo:** "Ascending Labyrinths" (decisão do designer; antes "Torres dos Labirintos", provisório).
- **Lançamento (decisão do designer):** o jogo só vai a público quando o **Lobby 2** estiver pronto, com as duas
  torres dele (Torres 3 e 4). Até lá, os testes são no Studio.
- **Gênero:** RPG de ação coop, 1 a 4 jogadores, baseado em runs.
- **Run:** uma torre com 5 andares-labirinto curtos + boss final.
- **Duração:** 15 a 20 min por run (~3 min por andar).
- **Plataforma:** celular primeiro.

## Mundo e temas (decidido pelo designer)

- **10 torres em 5 lobbies, 2 torres por lobby.** O jogador sai do fundo de um abismo e sobe até o cosmos. Cada lobby
  tem a sua estética, e cada uma das duas torres dele, um subtema (o visual das peças acompanha).

| Lobby | Tema | Torres |
|---|---|---|
| 1. O Abismo | cavernas profundas, ruínas subterrâneas, cristais, ossos, criaturas ancestrais | 1 e 2 |
| 2. A Superfície | cidades abandonadas, floresta pós-apocalíptica, templos esquecidos, a natureza retomando o mundo | 3 e 4 |
| 3. O Firmamento | ilhas flutuantes, montanhas suspensas, arranha-céus nas nuvens, árvores colossais | 5 e 6 |
| 4. O Vazio Estelar | plataformas planetárias, estações espaciais, naves, civilizações extraterrestres | 7 e 8 |
| 5. O Cosmos | galáxias, buracos negros, entidades cósmicas | 9 e 10 |

- **Referências:** mitologias grega, nórdica e xintoísta (conversa de ideias em [Ideias.md](Ideias.md)). Em aberto:
  misturar as três em todos os lobbies (sugestão da conversa) ou uma por lobby. Sugestão: do xintoísmo, que é uma
  religião viva, usar o folclore (kitsune, oni, torii, talismãs) em vez de nomes de divindades.
- **Nomes das peças: peça base + marca da torre** (decisão do designer). A peça base diz a linha e o slot ("Gibão do
  Combatente", "Luvas"); a marca é o subtema da torre e diz de que torre a peça é, o que importa para a Ressonância.
  A raridade é a cor e não entra no nome. Marcas no formato "de X", que não mudam com gênero nem plural.

| Torre | Subtema | Marca | Exemplos |
|---|---|---|---|
| 1 | fundo do abismo: ossos, obsidiana, escuridão | de Osso | Faixa do Combatente de Osso, Luvas de Osso |
| 2 | ruínas de cristal, subindo para a superfície | de Cristal | Couraça do Guardião de Cristal, Soco Inglês de Cristal |
| 3 a 10 | a definir | | |

  - Escala: cada torre tem 30 armaduras e acessórios (5 linhas × 6 slots) e até 28 armas, ~300 a 580 peças nas 10
    torres. Com a regra, são ~70 nomes escritos à mão (bases + marcas).
  - A Torre 1 mudou junto: Luvas de Couro → Luvas de Osso, Soco Inglês de Ferro → Soco Inglês de Osso (o save guarda o
    id, nada se perde). O maior nome hoje é "Pulseira do Combatente de Cristal" (33 letras); com o "+10", os títulos
    das janelas diminuem um pouco a letra em vez de cortar o nome.
  - Descartados: nome único por peça (~300 a 580 nomes, e o nome não diz a linha nem a torre); híbrido, com armas de
    nome mitológico próprio; mesmo tema + numeral ("Gibão Abissal II"); as marcas Obsidiana (nomes de até 35 letras),
    Abissal (adjetivo: muda no plural) e do Tártaro na Torre 1; Rúnico e das Ruínas na Torre 2.
- **Chave de acesso: leva a marca da torre que abre** (decisão do designer): a "Chave de Cristal" libera a Torre 2.
  Descartados: a marca da torre onde a chave cai e "Chave da Torre N".
- *A definir:* como os 5 lobbies ficam no jogo (hoje um lobby só, com os portais 1 e 2; decidir antes da Torre 3: áreas
  do mesmo mapa ou places separados) e os modelos das peças no tema de cada torre.

## Andares

- **Torre 1 nova: Caverna das Profundezas (decisões do designer, 28/11/2026; detalhes no Guia de Designer, seção 5).**
  A Torre 1 troca o labirinto de salas pelas cavernas do guia: grutas de 80 a 220 studs ligadas por bocas e
  gargantas numa grade de 7 × 7 células de 224 studs, sorteada por semente; cada gruta acorda (os mobs nascem) quando
  o grupo entra; o andar termina no **Portal da Dobra**.
  - **As grutas não fecham (designer, 28/11, depois de testar):** os túneis ficam sempre abertos. A **única passagem
    fechada** é a da penúltima gruta do caminho para a Gruta do Portal (a do puzzle): o **Véu de Cristal** fica ali e
    só abre quando o grupo derrota **80% dos mobs do andar**, para ninguém atravessar até o puzzle sem lutar. Os mobs
    da Gruta do Portal ficam atrás do Véu e não entram na conta; os dos ramos entram. Quantos mobs cada gruta terá é
    sorteado no começo do andar (semente + tamanho do grupo), para a meta existir desde a entrada. HUD: "Mobs x/y" e
    depois "Passagem aberta!". Descartado: o Véu do guia em toda gruta, com o grupo puxado para dentro (testado: o
    designer não gostou).
  - **Duração:** a decisão era ter os 30–35 min do guia com a recompensa por run ~1,8× maior. **Medido no playtest
    (28/11, solo, 1ª run): 14:26** (andares de 2:47 a 3:31, Fornax 1:38), quase igual às runs antigas: o ×1,8 fica
    **descartado** (a premissa da run mais longa não se confirmou).
  - **Playtest de 28/11 (designer): fácil demais** (nenhuma morte, nenhuma poção; a 1ª run levou do nível 1 ao 10). A
    passagem dos 80% ficou "muito legal" (obriga a lutar, ganhar XP, Gold e pontos). Ajustes (só na Torre 1, em
    `Balance/Towers` e `Balance/Bosses`; a Torre 2 fica como está até ser jogada):
    - **XP ÷ 4** (mob 2, Fornax 375): a 1ª run solo termina no **nível 6** (575 XP; grupo de 4: nível 7) e o nível 10
      vem em ~4 runs (~1 h). O Gold não mudou. Descartados: metade do XP (nível 8 na 1ª run, não chega no 5–6) e 1/3
      (nível 7).
    - **Dano dos mobs × 1,5** (Brutamontes 12 → 18 no andar 1, 26 no andar 4).
    - **Fornax:** dano × 2 (60 / 44 / 48), aviso 15% mais curto, recuperação ~40% menor, pausa entre golpes 1,0 → 0,6 s,
      anda 9 → 11 (o jogador anda 18): golpe pesado em sequência ~10,7 → ~31 de dano/s; 3 golpes pesados derrubam 150
      de vida. Descartados: ×2,5 bem mais rápido (erro vira morte na hora) e ×1,5 um pouco mais rápido.
    - Meta do designer: o jogador precisa usar poção e tomar pelo menos um game over na primeira tentativa.
    - **2º playtest (28/11, solo, personagem zerado): aprovado.** 16:09 (andares 3:35 / 2:41 / 3:38 / 4:34, Fornax
      1:42), terminou no **nível 6** (como previsto), gastou as 3 poções de Vida, sem game over. O designer: "a mecânica
      da Torre 1 ficou muito boa" (dano, XP, nível); dificuldade que cresce e obriga a decidir rápido e calcular a vida
      de cada run. Próximo passo: a parte gráfica da torre (fases do guia).
  - **Placas acendem o Portal (designer):** o puzzle de placas continua, dentro da Gruta do Portal: limpar a gruta faz
    as placas aparecerem; com todas ativas, o Portal da Dobra acende. O Portal é o **checkpoint** (revive os mortos,
    enche vida e mana) e leva o grupo junto. Descartado: só limpar a gruta (o guia não tem puzzle).
  - **Torre 2 fica no labirinto atual** até o designer desenhar os andares dela. Desenhados em 14/12: a Cripta das
    Almas Esquecidas (ver "Torre 2 e escolha de torre > Cripta das Almas Esquecidas").
  - **Ordem:** primeiro a torre jogável em Parts (formas das grutas, gerador, Véu e Portal, com os mobs de hoje) para
    medir o tempo da run; depois Terrain, os 4 ambientes do MVP, segredos, peças e efeitos (fases do guia).
  - **Construído (28/11, greybox em Parts, testado):** gerador por semente (20 sementes por andar, todas válidas),
    grutas e gargantas, a gruta acorda a 12 studs da borda, mobs a 30+ studs das bocas, a passagem dos 80%, placas na
    Gruta do Portal, Portal da Dobra (checkpoint, grupo junto), andar 5 fixo (Antecâmara + arena redonda de 280) e o
    wipe refazendo o mesmo andar. HUD: "Mobs x/y", "Placas", "Portal da Dobra x/y"; zoom máximo da câmera 45 na torre.
    A Torre 2 continua no labirinto.
  - **Valores iniciais (o guia não fixa; ajustar no playtest, tudo em `Balance/Caverns`):** Gruta Longa de 120 × 200
    (o guia diz 240, que ocuparia duas células); tamanho das grutas sorteado por pesos (andares rasos com P e M, fundos
    com M, Longa e G); mobs para 4 jogadores como no guia e, com menos, × 0,55 / 0,70 / 0,85 (1 / 2 / 3 jogadores),
    nunca menos de 3; ramos são uma gruta de combate sem prêmio por enquanto.
  - **Caverna em Terrain (28/11, etapa 1 da parte gráfica):** cada andar ganha rocha de Terrain só em volta das
    grutas e gargantas (casca de 8 studs), gerada quando o andar nasce e apagada quando acaba: chão plano onde se
    luta, paredes irregulares (para fora na base, avançando só acima de 10 studs), teto em cúpula na altura do guia
    (P 45–55, M/Longa/Portal 55–68, G 70–88, Entrada 40–46, arena 100–112). Decoração com as malhas do lobby:
    estalactites (Presas do Teto, pontas sempre acima de 12 studs), estalagmites (Agulhas de Pedra) e rochedos de
    Terrain no chão (obstáculos e cobertura, até 15% do chão, longe das bocas, do Portal e das placas; os mobs não
    nascem em cima), pedras na base das paredes e **Gotas da Fenda** (estalactite com gota de cristal roxo) com luz
    roxa, que são as fontes de luz das grutas até a etapa dos ambientes. Luz da torre: caverna escura como o lobby
    (a Torre 2 continua com a luz de dia). Medido: andar 1 em ~0,25 s, andar 4 em ~0,6 s (o servidor para esse tempo
    na troca de andar). Rede de segurança: quem atravessar o chão volta para a entrada, sem dano.
  - **Ambientes (28/11, etapa 2 da parte gráfica):** cada andar sorteia um ambiente da lista dele, sem repetir o
    do andar anterior (andares 1-2: Galerias de Musgo-Lume ou Veios da Fenda; 3-4: Poços de Calor ou Cisternas
    Afogadas; 5: lava); o recomeço do andar mantém o mesmo e o HUD mostra o nome. Cada um tem rocha, chão, luz e
    peças próprias: Musgo-Lume (rocha esverdeada, musgo, Musgo-Lume que brilha, plantas, esporos, grama com mato em
    ~3 de cada 4 grutas), Veios (drusas, Cristais Errantes flutuando, veios roxos nas paredes), Poços (rocha
    avermelhada, muitas rachaduras de lava, poças de lava com vapor), Cisternas (rocha fria, poças de água rasa com
    luz ciano, musgo e plantas). **Pedidos do designer:** pequenas rachaduras de lava no chão de todos os andares
    ("perto do manto"), musgo, cristais e um pouco de grama em algumas grutas; **as poças de lava da arena do chefão
    queimam: 5 de dano por segundo** em quem fica em cima (dano fixo, sem Defesa e sem a esquiva; não carrega a
    ultimate, para ficar na lava não virar um jeito de encher a barra); depois de jogar uma run inteira, as poças dos
    Poços de Calor também (as rachaduras continuam só enfeite);
    **faíscas vermelhas** no ar do andar do chefão e saindo das poças; **pontinhos brancos e roxos flutuando**, poucos,
    nos outros andares. Os perigos de cada ambiente do guia (faísca dos cristais, gêiseres, correnteza) ficam para
    uma fase própria; os Cristais Errantes ainda não giram (efeito do cliente).
  - **Peças principais (28/11, etapa 3 da parte gráfica; decisões do designer):** **Portal da Dobra feito por código**
    (plataforma redonda de pedra lavrada, ~28 de diâmetro, com um círculo de runas que acende e três Cristais
    Errantes girando em cima; coluna de luz enquanto alguém espera nele), **placas rúnicas** (pedra hexagonal com uma
    runa que acende ao pisar), **Véu de Cristal** como parede de cristais com uma lâmina de luz, que **estilhaça** em
    faíscas quando a passagem abre, e a **Ponte dos Poceiros**: nos Poços de Calor, uma gruta de combate com duas
    bocas opostas ganha um **rio de lava** de parede a parede (22 de largura, margens irregulares em rampa) e a ponte
    de tábuas e corrimãos de metal de Áuren por cima (se a gruta tem boca do lado, o rio sai do meio para não engolir
    a boca). **Cair no rio queima (5/s)** e dá para sair andando pela margem; os mobs não nascem nele. Medido: 81% dos
    andares dos Poços têm gruta só com duas bocas opostas; com o rio fora do meio, 100%. Também: raízes penduradas
    (Musgo-Lume), entulho (pedrinhas na base das paredes, todos os ambientes) e os Cristais Errantes girando e
    flutuando (efeito só no cliente). O Baú do Poceiro ficou para os segredos (abaixo).
  - **Troca de andar aos poucos (28/11, pedido do designer):** a caverna é montada em pedacinhos (o servidor cede a
    vez a cada ~20 ms) enquanto o grupo espera parado numa **tela de passagem** escura com uma fala da Dobra ("A
    Dobra rearranja as pedras..."). Medido: a maior parada do servidor caiu de ~1.000 ms para ~60 ms; a troca leva de
    0,7 s (andar do chefão) a ~2 s (andar 4 com grutas G). Vale também para o wipe (o andar é refeito igual).
  - **Fornax completo (28/11, etapa 4; decisão do designer: "completo", Fornax antes da Lasca-Viva):** ~40 studs (o
    modelo é escalado ×3,6; a caixa de colisão é 22 × 36 × 16) e os golpes do guia, com os MESMOS danos aprovados no
    playtest 2 (60/44/48, pausa 0,6 s): **Punho de Basalto** (leque de 70° à frente; fase 2+: soco duplo, o segundo
    mira de novo), **Veios Despertos** (6 linhas de magma em raios; quem pula escapa; fase 2 as linhas ficam acesas
    2,5 s e na 3, 3,5 s, queimando 15/s) e **Pedra do Poço** (no jogador mais longe, círculo de 8; deixa poça de magma
    de 7 por 8 s, 10/s; recarga própria de 7 s: sem ela, com o jogador longe ele só arremessava e nunca chegava perto).
    Começa **dormindo** encostado na parede norte e acorda quando alguém passa do centro (ou bate nele). **3 fases**:
    em 66% e 33% da vida sai a ultimate **Erupção do Último Poço** (3,5 s de rugido com o chão avermelhando e o aviso
    "Suba nas Plataformas dos Poceiros!"; depois 5 s de chão em magma, 20/s fixo em quem não está numa plataforma) e
    então ele ajoelha com o **Coração de Brasa exposto** (6 s, leva dano ×2). Fase 3 (fúria): o Coração fica aceso em
    roxo com faíscas roxas e ele emenda dois golpes. **4 Plataformas dos Poceiros** na borda da arena (pedra, tábuas,
    degraus e braseiro). Câmera do andar do chefão até 75 studs.
  - **Fornax fechado (28/11; decisões do designer):** na **fúria** (fase 3) a textura troca: a lava das frestas, os
    olhos e o Coração ficam roxos (`#3D1A5C` → `#8B36D6` → `#C18AFF`, guia seção 9), a pedra continua basalto (uma
    segunda ColorMap feita da aprovada por `scripts/fornax-furia.py`; tingir o brilho deixava a lava vermelho-escura).
    Quando ele cai, o **Observador** diz, em legenda embaixo da tela, "Alguém achou outro jeito." (guia) e a
    **Picareta do Último Poço** cai deitada no chão, brilhando em dourado: **troféu da conta** (designer: "Troféu da
    conta no lobby"). Cada participante com direito ao prêmio do chefão pega a sua chegando perto (8 studs) ou pelo
    prompt, uma vez por conta, nos 8 s antes da volta ao lobby; salva na hora (save **v11**, `trophies`). No lobby, um
    pedestal de pedra na frente do Marco dos Recordes mostra a Picareta **só para quem tem** (os outros veem o pedestal
    vazio). **Descartados pelo designer:** as placas de basalto que caem na troca de fase (com ou sem virar
    Lascas-Vivas) e os cristais roxos crescendo no corpo a cada fase.
  - **Lasca-Viva (28/11, etapa 4; decisões do designer):** substitui o Brutamontes em todas as grutas da Torre 1 (a
    Torre 2 continua com Brutamontes e Arremessador), com os **mesmos números** dele (60 de vida, 12 de dano = 18 na
    Torre 1, golpe a cada 1,5 s; ajustar depois de jogar). Do guia: **Cabeçada** (se encolhe com aviso de 0,6 s e a
    faixa no chão, investe ~9 studs em linha reta e fica **tonta 0,8 s**), **bandos de 3-4** que nascem juntos (a
    quantidade por gruta não mudou), **ponto fraco nas costas** (o cristal leva dano ×1,5 de quem bate por trás) e a
    **morte** (esfria: o brilho apaga e a cor vai para o cinza; o cristal estoura em faíscas roxas). Ganhou uma luz
    pequena laranja (a brasa de dentro): sem ela, no escuro da caverna, era só uma silhueta preta (guia: luz de
    recorte nos inimigos). Modelo do Tripo com a textura própria (`ServerStorage.PersonagensModelos.LascaViva`),
    animado pelos ossos no cliente (anda, se encolhe, investe, tonta).
    **Depois de testar (designer, 28/11): mais rápidas e com um ataque de pulo.** Andam a 15 (era 12; o jogador anda
    16). **Salto**: com o alvo entre 12 e 26 studs, marca um círculo de 6 onde ele está (0,8 s de aviso), pula em arco
    (0,5 s no ar) e cai em cima (o mesmo dano da cabeçada); fica meio tonta (0,4 s); recarga própria de 5 s. Pega quem
    se afasta do bando. O salto não espera a recarga normal do golpe (só 0,5 s depois do anterior): com ela, a Lasca
    chegava perto antes e nunca saltava (teste).
  - **Segredos (28/11; decisões do designer):** a chance do guia por andar (25%, 40%, 55%, 70%; nunca no andar 5;
    medido em 400 andares de cada: 24%, 38%, 55%, 75%). A **Gruta Esquecida** (quadrada, 80 a 100, teto 40-50) fica
    numa célula livre ao lado de uma gruta de combate (caminho ou ramo), nunca no caminho; a **Vereda Oculta** (14 ×
    16) sai do meio de uma parede SEM boca dessa gruta (a parede fica lisa ali). As **4 bocas do guia** dos ambientes
    que existem, sorteadas entre as do ambiente, sempre com duas pistas (visual + partícula):
    - **Parede Rachada** (todos): rachaduras roxas que brilham na rocha e pó caindo; **3 golpes** a derrubam (a cada
      golpe o pó cai e as rachaduras acendem mais; a rocha some e as pedras saltam);
    - **Toca de Raiz** (Musgo-Lume): cortina de 5 raízes na frente de um buraco com luz verde e esporos saindo; **2
      golpes em cada raiz**; a passagem abre quando a última cai;
    - **Cristal Adormecido** (Veios da Fenda): uma drusa apagada e cinza ao pé da parede, com faíscas roxas fracas;
      **1 golpe** acende o cristal e a parede cede;
    - **Cortina d'Água** (Cisternas): uma cascata (faixas de água rolando, névoa e respingos, luz ciano) na frente da
      boca; atravessa-se andando.
    Abriu: o grupo todo vê "VEREDA OCULTA". Os golpes que acertam a boca são os mesmos do combate (qualquer golpe ou
    habilidade). Dentro: **0 a 3 Lascas-Vivas** de guarda (escala com o grupo; não contam para o Véu: o segredo é
    opcional), o **Baú do Poceiro** e, se alguém do grupo ainda não tem as 8, uma **Tábua dos Poceiros** ("Tábua ou
    Baú": a Tábua some quando o grupo inteiro já tem todas). **Baú** (designer: "Gold + chance de peça"): cada jogador
    abre o seu, **40 a 60 Gold** e **25%** de uma peça da torre (Rara com a chance do chefão, pela Sorte de quem abre).
    **Tábua:** cada jogador fica com a PRÓXIMA que a conta não tem (a história em ordem), uma por andar, e lê numa
    janela; a conta guarda (save **v10**, `tablets`). O wipe refaz o andar igual (a boca fecha de novo), mas quem já
    pegou a Tábua ou abriu o Baú daquele andar não pega de novo na mesma run (nem saindo e voltando). A Bússola não
    aponta segredos; de dentro da Gruta Esquecida, aponta a saída pela Vereda.
    **As 8 Tábuas** (textos aprovados pelo designer; ★ = do guia; em `Shared/Story/Tablets`): 1 a primeira descida
    ("o primeiro calor a gente sente nos dentes"), 2 ★ trinta braças, 3 ★ as luzes da cidade, 4 o Tomé no Poço Sete, 5
    o homem do Conselho e a Mana, 6 ★ o Último Poço fechado e a picareta, 7 os poços mudando (a Dobra), 8 a pedra do
    Último Poço se mexeu (o Fornax).
    **Releitura (29/11):** no **Arquivo Soterrado** do lobby, a Estante dos Poceiros tem 8 nichos; cada jogador vê só
    as Tábuas que a conta já achou e relê pelo prompt "Ler" (a mesma janela de quando achou).
    **Ainda não:** as outras bocas do guia (Escora Solta, Pedras-Eco: ambientes que ainda não existem),
    mob raro, atalho e cosmético na Gruta Esquecida.
  - **Perigos dos ambientes (28/11; decisões do designer):** dano **médio**, fixo como a lava (a Defesa não reduz; a
    esquiva escapa), **só nos jogadores** (as Lascas não levam), **poucos e lentos**, sempre ativos nas grutas de combate
    (caminho, ramos e a do Portal), mas só disparam com alguém do grupo na gruta. O aviso é o círculo vermelho no chão e
    movimento (guia: luz que pulsa, faísca, tremor).
    - **Musgo-Lume:** nenhum (o andar de aprender, guia).
    - **Veios da Fenda:** 1 a 2 **cristais** por gruta; a cada 7 s o cristal pulsa e treme (aviso de 1,2 s, círculo de
      8) e solta faísca: **16** (≈ um golpe da Lasca no andar 1; 16% da vida no nível 1, 6% no nível 10).
    - **Poços de Calor:** 2 a 3 **gêiseres** por gruta (boca rachada em brasa num anel de pedras, com um fio de vapor);
      a cada 6 a 9 s o vapor engrossa e as pedras tremem (aviso de 1 s, círculo de 5), depois sobe um jato de vapor:
      **26** e um arremesso para cima (~22 studs; ≈ um golpe no andar 3).
    - **Cisternas Afogadas:** um **canal** de água rasa (18 de largura) de parede a parede numa gruta do caminho, como o
      rio de lava dos Poços (mesma escolha de gruta), com **correnteza** de 8 studs/s e espuma mostrando o sentido. Sem
      dano. Medido: atravessar leva ~1,2 s e arrasta ~8 studs; contra a correnteza o jogador sobe a ~10 studs/s; parado,
      desce a 8. Os mobs também são arrastados. A água fica 1,2 abaixo das margens: com o nível das poças (0,25), o
      personagem nadava no canal.
    Descartados: dano leve (10/15: o grupo ignoraria o aviso) e forte (24/40: dois gêiseres tiram 80% da vida no nível
    1); acertar os mobs (atraí-los para o aviso); correnteza nas poças (pouco visível) e canal com dano; muitos perigos
    (a gruta vira campo minado) e perigos só durante a luta.
  - **Desempenho e acabamento (28/11, fase 10 do guia):** medido no Studio (pior das 4 direções na altura do
    jogador, sem sombras; referência para 60 fps na maioria dos aparelhos: ~800 mil triângulos e ~600 draw calls):
    lobby 317 mil / 342 (o mais pesado), Musgo-Lume 74 mil / 97, Veios 85 mil / 100, Poços (andar 4) 146 mil / 171,
    Cisternas (andar 4) 169 mil / 206, arena do Fornax 61 mil / 63; 60 fps no PC em todos (o simulador do Studio não
    imita o processador do celular). Um andar tem de 1.100 a 2.100 peças e 18 a 107 luzes; só um andar existe por
    vez (o velho é apagado antes de o novo ser montado). Corrigido: as peças da Torre 1 (drusas, Portal, placas, Ponte,
    cristais do Véu, raízes) agora apoiam a base no chão (o pivô do cache era o centro da peça). **Celular só em
    paisagem** (designer: `StarterGui.ScreenOrientation = LandscapeSensor`; place v210). **HUD no celular pequeno**
    (Galaxy A06, 705 × 338): o painel de vida, o quadro da missão e a barra de habilidades ocupam muito da tela, a faixa
    da Bússola cobre o painel de vida e a barra fica onde nasce o botão de pulo; o painel Personagem cabe, mas com letra
    miúda. **Decisão do designer: fica para a arte da interface** (o layout atual é provisório). A janela da Tábua já
    se ajusta à tela.
  - **Ainda não:** elite (o Caldeirão não tem malha),
    Brasa de Áuren, os outros mobs do guia (Pilão, Gira-Brasa) e o fator exato da recompensa (sai do tempo medido
    da run nova).
- Cada andar é um labirinto gerado a partir de salas sorteadas: **8 a 12 salas**, sempre com caminho garantido
  da entrada até a sala do puzzle.
- Um **puzzle simples (30 a 90 s)** abre a escada (o **checkpoint**) para o próximo andar.
- **Todo puzzle precisa de versão solo.**
- *Protótipo:* puzzle de 2 a 3 placas de pressão na sala do Puzzle; cada placa fica ativada depois de pisada
  (solo: uma por vez; grupo: cada um pisa uma). Todas ativas = a saída (escada) abre; pisar nela = checkpoint.
- *Protótipo:* a sala de Entrada é zona segura para ACORDAR mobs (um mob dormindo não acorda vendo alguém lá
  dentro; um mob já acordado continua perseguindo). Evita emboscada no instante em que o andar começa.
- **Boss:** no último andar da torre (andar 5), a sala do puzzle é substituída por uma **arena** (2 salas de
  comprimento, na borda do labirinto) com o boss. Vencer o boss conclui a torre.
- **Cada boss é único** (tema, habilidades e moveset próprios). Os ataques são dados (Balance/Bosses): a IA é
  genérica e executa a lista de cada boss.
- **Chefões com modelo do Tripo (decisão do designer, 26/11/2026):** Torre 1 = **Golem de Obsidiana e Magma** (no
  lugar do Guardião da Torre; combina com os Poços de Calor da Caverna das Profundezas); Torre 2 = **Kokuryū**, o
  dragão do design do lobby (no lugar do Geomante das Rochas). Os golpes continuam os de antes por enquanto (o Golem
  usa os do Guardião; o Kokuryū, os do Geomante); golpes de dragão ficam para depois. Os modelos vieram sem esqueleto:
  o movimento é por código (respira parado, balança ao andar, recua no aviso e dá um tranco no golpe) e o aviso deixa o
  modelo vermelho. Descartado por enquanto: esqueleto e animações do Tripo (mais trabalho; difícil no dragão-serpente).
  - **Golem em pedaços (decisão do designer, 26/11/2026):** com o modelo inteiro ele parecia "uma estátua batendo". Foi
    cortado em 10 pedaços de pedra (tronco, cabeça, braço e antebraço, coxa e canela de cada lado) com bolas de lava
    nas juntas, e cada pedaço é animado por código: parado respira; andando alterna as pernas e balança os braços; no
    aviso do golpe pesado ergue os dois braços acima da cabeça e no golpe bate no chão; no aviso do pisão levanta a
    perna direita e abre os braços, e no golpe pisa. O Kokuryū continua inteiro (vale pensar em gomos depois).
  - **Golem com esqueleto (decisão do designer, 26/11/2026):** o designer gerou o Golem de novo no Tripo com rig
    humanoide (predefinição Mixamo) e ele substituiu a versão em pedaços: as mesmas poses agora giram os ossos, e o
    corpo dobra sem cortes e sem as bolas de lava. A versão em pedaços fica guardada como reserva. Para os próximos
    chefões e NPCs humanoides do Tripo: gerar com rig Mixamo, pose em T ou A, de frente e sem pedestal.
  - **Kokuryū com esqueleto (26/11/2026):** o designer gerou o dragão de novo no Tripo com rig (tipo "Outro"). O
    Tripo errou na cauda: onde ela passa por cima do corpo, os tubos ficaram fundidos num nó e o esqueleto saiu com o
    laço e a ponta da cauda como ramos soltos, mais um osso perdido no nó; animando, o nó rasgava. No Blender o nó virou
    um bloco só e o laço e a ponta só mexem longe do nó. Animação própria de serpente: flutua, o pescoço ondula; Chuva
    de Rochas = empina a cabeça e a sacode a cada onda; Onda Sísmica = sobe o corpo e despenca, com a cauda chicoteando;
    Rajada de Pedra = recolhe o pescoço e estica para a frente com a boca escancarada. Os golpes continuam os do
    Geomante (golpes de dragão de verdade ficam para depois).
  - **Terceiro golpe do Golem: Fissura de Magma (decisão do designer, 26/11/2026).** Com só os dois golpes de perto
    (golpe pesado até 12 studs, pisão até 9), quem se afastava nunca era atacado: o Golem anda a 9 studs/s e o jogador
    a 16. A Fissura é o golpe de longe: só sai com o alvo entre 10 e 28 studs; ele ergue o braço direito, soca o chão e
    uma rachadura de lava corre em linha reta (faixa de 26 × 5 à frente dele). Aviso de 1,3 s, 24 de dano (entre o
    pisão, 22, e o golpe pesado, 30) e 1,4 s de pausa. De perto nada mudou. Descartados: a Investida (movimento novo,
    risco de prender o jogador no canto) e o Arremesso de Pedra, guardado para o próximo chefão.
  Os ids internos continuam "TowerGuardian" e "Geomancer". A missão e as falas passaram a citar os nomes novos.
  - **Guia de Designer (27/11/2026, `docs/Guia de Designer — Lobby 1.md`):** quando discorda deste resumo, vale o guia.
    Torre 1 = **Fornax** (nome aprovado pelo designer em 28/11; malha nova do Tripo com esqueleto Mixamo); Torre 2 =
    um cavaleiro de armadura com espinhos (ruína metalizada, mobs esqueletos de metal). Moveset, fases e arena do
    guia: no jogo desde 28/11 (ver "Fornax completo" em Andares).
  - **Texturas próprias (decisão do designer, 28/11/2026):** a textura do Tripo não é usada; cada personagem ganha UV
    nova e os 5 mapas do guia (seção 9) feitos no Blender. Piloto aprovado: o Fornax (basalto, lava nas frestas,
    Coração de Brasa roxo no peito). Ajustes medidos no Studio: o basalto ficou um degrau mais claro que os hex do guia
    (senão o corpo vira uma mancha preta) e a força do brilho é 1,2 (com 3 a lava estoura em amarelo). A cor do brilho
    vem da textura (o Roblox multiplica o brilho por ela): na fase 3 o roxo entra trocando a textura, não o tint.
    Feitas as 8 (28/11): Fornax, Lasca-Viva, cavaleiro, esqueleto de metal, Kokuryū (esticado), Ariadne, Brokk e
    Tanu, com o esqueleto do Tripo de cada um. Modelos em `ServerStorage.ChefoesModelos` (Fornax = TowerGuardian, no
    jogo; Cavaleiro e Kokuryu guardados) e `ServerStorage.PersonagensModelos` (Lasca-Viva, EsqueletoMetal e os 3 NPCs).
    Ariadne, Brokk e Tanu já estão no lobby com o modelo novo (28/11; parados na pose do Tripo, braços para baixo),
    com o retoque pela arte de cada um (rosto pintado, capa e cinto da Ariadne, braços e latão do Brokk com os olhos
    atrás das lentes, haori aberto com moedas do Tanu);
    Lasca-Viva e esqueleto ainda não entram nos andares (os mobs continuam com o greybox).
  - **Kokuryū = chefão secreto da Torre 2 (decisão do designer, 28/11/2026):** não substitui o chefão da torre; entra
    como um **segundo chefão numa sala secreta** de um dos andares 1 a 4. A sala existe em **5% das runs** (média de
    20 runs, ~6 h, até a primeira; 64% dos jogadores a acham em 20 runs). Descartados: substituir o chefão (sorteio no
    andar 5), 3% (média de 33 runs, só 46% em 20 runs) e 10% (vira quase comum: 88% em 20 runs). **Como se acha
    (designer, 28/11):** a sala aparece num dos andares da Torre 2 e é achada **explorando o andar**: é uma sala
    secreta, sem aviso. A definir: o que esconde a entrada (parede falsa, passagem estreita...), a recompensa (as
    lendárias da Torre 2 ficam com ele ou com o cavaleiro?) e se a vitória conta para alguma coisa. **Confirmado em
    14/12** com a Cripta das Almas Esquecidas: ele dorme no santuário funerário escondido sob a cidade.
- *Protótipo:* boss "Guardião da Torre": golpe pesado à frente + pisão em círculo, ambos com aviso no chão;
  1200 de vida (+50% por jogador extra), Defesa 10, imune a empurrão; dá 1500 XP e 300 Gold a cada jogador.
- **Torre concluída:** aviso "TORRE CONCLUÍDA" e uma run nova começa no andar 1. *Futuro:* voltar a um **lobby**
  onde os jogadores escolhem a torre (e outras funções a definir).
- **Dificuldade por andar:** +1 mob por sala de combate **a cada 2 andares** e +15% de vida e dano nos mobs
  a cada andar (valores iniciais, ajustáveis).

## Recompensas

- Mobs dão **XP e Gold**.
- **XP no coop:** todos os jogadores perto do mob quando ele morre ganham o XP inteiro.
- **Gold e loot são individuais:** cada jogador recebe a sua parte.

## Atributos

Sete atributos, iguais para todas as classes (substituem a lista antiga com Agilidade e Foco):

| Atributo | Efeito |
|---|---|
| **Força** | Aumenta o dano físico: golpes, espadas, arcos, adagas, tudo que causa dano físico. |
| **Vitalidade** | Aumenta a vida máxima (pontos fixos por ponto de atributo). |
| **Inteligência** | Aumenta o dano mágico e o dano de armas mágicas. |
| **Sabedoria** | Aumenta a mana máxima. |
| **Destreza** | Aumenta a stamina. Mais stamina = mais habilidades usadas em sequência. A stamina regenera depois de alguns segundos sem uso. |
| **Defesa** | Aumenta a armadura, que reduz o dano físico e o mágico na mesma proporção. Atributo do tank. |
| **Sorte** | Aumenta a chance de crítico, a taxa de drop dos mobs e a chance de achar baús secretos no mapa. |

- **Recursos: cada habilidade declara o próprio recurso, pela NATUREZA dela** (não pela classe):
  - **Stamina:** golpes, armas e movimento. A **esquiva** sempre gasta stamina, em todas as classes.
  - **Mana:** Chi, sagrado, elemental e cura.
  - Cada classe fica num ponto do espectro: **Lutador** quase só stamina; **Monge** híbrido (o caminho Chi gasta
    mana); **Paladino** golpes de arma (stamina) + poderes sagrados (mana); **Mago e Sacerdote** quase só mana
    (stamina para esquivar). Assim Sabedoria e Destreza valem conforme a build e as três poções servem para alguém.
  - Descartados: um recurso por classe (Sabedoria inútil para físicos, Destreza inútil para magos) e custo duplo
    (duas barras a gerenciar em toda ação).
  - **Mana e stamina começam em 100** para todas as classes (Sabedoria e Destreza somam a partir daí).
  - O **Lutador já tem uma habilidade de mana** (Foco Interior, ver Classes), para a Sabedoria ter uso desde a
    classe inicial.
- **Defesa:** `redução de dano = Defesa / (Defesa + 40)` (10 → 20%, 27 → 40%, 100 → 71%; **nunca chega a
  100%**: tank invencível é antijogo). A constante era 100, mas a bateria de atributos mostrou que a Defesa rendia
  pouco nos valores reais (27 pts = 21%) e perdia sempre para a Vitalidade.
  - **Objetivo de design do tank:** o tank precisa se sentir **útil e até indispensável na party**, e um jogador
    focado em Defesa/Força/Vitalidade deve conseguir **zerar uma run solo** (com bastante desafio).
  - *A decidir (próximo passo de design):* sistema de **aggro** (mobs focam o tank) para o tank ter papel claro no
    grupo; hoje os mobs atacam o jogador mais próximo.
- **Sorte é GLOBAL:** afeta tudo que é chance de coisa boa (exceção: o fortalecimento de equipamentos, ver
  "Equipamentos").
  - **Crítico:** `5% + 0,5% × Sorte`, crítico causa **1,5×** de dano.
  - **Achados raros** (regra única, `Formulas.luckChance`): `chance base × (1 + Sorte / 50)` (a cada 50 pts as
    chances dobram). Hoje: **Coração** e **equipamentos** (Raro do item do chefe, drop dos mobs). Futuro: gemas,
    baús, salas secretas.
  - No coop, os achados usam a **maior Sorte entre os jogadores perto** (ter alguém sortudo ajuda o grupo).
- **Inteligência** não tem uso para o Lutador (sem dano mágico); o painel não avisa (decisão do designer).
  A **Sabedoria** serve ao Lutador pelo Foco Interior (mais mana = mais usos seguidos).
- Cada classe tem **2 atributos com scaling extra**.
- **Fórmula de dano:** `Dano = Base × (1 + 0,02 × Atributo × M)`
  - `Atributo` = Força para dano físico, Inteligência para dano mágico;
  - `M = 1` para atributos comuns; `M = 1,5` para os atributos de scaling da classe.
- **3 pontos de atributo por nível.**
- **O jogador escolhe em qual atributo colocar cada ponto.** Botão **"distribuir recomendado"**: coloca os pontos
  nos atributos de scaling da classe.
  - *Implementado:* ao subir de nível os pontos ficam LIVRES; janela **Personagem** (tecla C / botão X / botão
    "Personagem" na tela, sempre visível) > botão **Distribuir pontos** (janela própria) com +1 por atributo, prévia
    do efeito, ★ nos atributos de scaling e botão "Recomendado". Mostra o valor distribuído e, em verde, o que o
    equipamento soma. O servidor valida cada pedido. Para refazer os pontos: **reset na loja** (Gold).
  - O equipamento soma **por fora** dos pontos distribuídos: o reset só devolve os pontos distribuídos.

## Classes e builds

Cada classe primária evolui para uma classe avançada (detalhes de habilidades em [Ideias.md](Ideias.md)):

| Primária | Avançada |
|---|---|
| Mago | Arcanista |
| Bruxo | Necromante |
| Soldado | Pistoleiro |
| Engenheiro | Ciborgue |
| Arqueiro | Caçador |
| Assassino | Ninja |
| Lutador | Monge |
| Curandeiro | Sacerdote |
| Guerreiro | Paladino |
| Berserker | (classe única, sem evolução) |

- **A classe avançada mantém as habilidades da classe primária.**
- **O que define as habilidades de fato é a build: arma + árvore de skills.**
- O jogador equipa **3 habilidades + 1 ultimate**, escolhidas entre os "caminhos" da classe.

**Classe do protótipo: Lutador** (o jogador começa como Lutador e depois evolui para Monge).

### As 4 classes do lançamento (decisão do designer, 13/12)

A Torre 2 ficou para depois: o próximo passo são as classes, as habilidades e os equipamentos delas.

| Classe | Papel no grupo | Linha de equipamento | Recurso principal | Armas (inicial → intermediária → avançada) |
|---|---|---|---|---|
| Lutador → Monge | dano corpo a corpo | Combatente | stamina | Luvas → Soco Inglês → Manoplas |
| Guerreiro → Paladino | tank (segura os mobs) | Guardião | stamina (o Paladino soma mana) | Espada Média → Espada Longa → Espada e Escudo |
| Mago → Arcanista | dano mágico à distância | Arcano | mana | Orbe → Cajado → Grimório |
| Arqueiro → Caçador | dano físico à distância | Ágil | stamina | Arco → Besta → Tomahawks |

- **Arqueiro é a 4ª classe** (escolha do designer). Eu recomendei o Curandeiro: fecharia os 4 papéis do grupo (cura e
  suporte) e usaria a linha Sagrado. O designer escolheu o Arqueiro. Ele repete o papel "à distância" do Mago, mas com
  dano físico (Força) e a linha Ágil; projéteis e mira no celular servem às duas classes.
  - Também descartados: Assassino (repete o Lutador, corpo a corpo rápido) e Bruxo (divide a linha Arcano com o Mago e
    precisaria de IA para os lacaios). O Curandeiro continua na lista das classes futuras.
- **Classes livres desde o início:** na tela de personagem o jogador cria qualquer uma das 4. Cada personagem tem nível,
  XP, atributos e equipamento próprios; Gold, baú, história, missões e acesso às torres são da conta. O save já guarda
  vários personagens por conta. Descartados: só o Lutador no começo, com as outras liberadas na 1ª vitória contra o
  Fornax; e uma missão de um NPC-mestre para liberar cada classe (mais história, mas atrasa quem quer jogar com amigos).
- **Ordem:** o plano era uma classe por vez, cada uma aprovada no jogo antes da próxima. **Mudou em 13/12:** o designer
  pediu as três juntas (Guerreiro, Mago e Arqueiro), com o kit do Guerreiro e do Arqueiro descrito por ele, o do Mago
  vindo do [Ideias.md](Ideias.md) e os números (dano, recarga, escala) decididos por mim. Kits e números abaixo, em
  "Guerreiro → Paladino", "Mago → Arcanista" e "Arqueiro → Caçador".
- **Todas as classes precisam vencer a torre sozinhas** (o GDD já pedia isso do tank).
- **Tela de personagem (decisão do designer, 13/12):**
  - **4 vagas por conta** (dá uma de cada classe; pode repetir classe). Vagas extras podem virar Game Pass quando houver
    mais classes. Descartados: 6 vagas e 3 vagas (com 3 não dá para ter as 4 classes).
  - **Aparece só na 1ª vez:** o jogador novo escolhe a classe ao entrar; depois nasce com o último personagem usado e
    troca pelo menu lateral (botão Personagens), só no lobby, fora da run. Descartados: a tela a cada entrada (um passo
    a mais sempre) e um lugar do lobby para trocar (altar ou espelho, que pediria uma peça nova no mundo).
  - **Apagar pode, com confirmação:** o jogador digita o nome da classe. O nível some para sempre; as peças que o
    personagem usava voltam ao baú (só apaga se couberem). Gold e o resto da conta não mudam. Descartado: vaga ocupada
    para sempre.
  - **Classes ainda não prontas aparecem "Em breve":** os 4 cartões ficam na tela; cada fase acende o da sua classe.
    Descartado: esconder as classes que ainda não estão prontas.
  - Regras que vieram junto (eu propus, o designer não mudou): personagem novo começa no nível 1 com a arma inicial da
    classe; a aparência continua a do avatar (só a arma muda); Gold, baú, poções, história, missões e o acesso às
    torres são da conta; a Torre 2 continua pedindo nível 10 do personagem, além do acesso da conta.
- **Drop com 4 linhas: 50% da linha da classe (13/12).** O drop sorteia o slot; numa peça com linha, a da classe do
  personagem sai em metade das vezes e as outras 3 linhas dividem o resto (`Gear.classLineChance`). Assim o conjunto da
  própria linha sai no mesmo ritmo de quando havia 2 linhas (tabela abaixo). Armas continuam só da classe do personagem.
  Com 4 linhas em vez de 2, sem essa regra, cada peça cairia com metade da chance. Simulação (20 mil jogadores, 1 chefão + ~110 mobs por run, ~17 min
  por run), tempo até o conjunto Comum completo da linha do jogador:

  | Sorteio da linha | Média | 90% dos jogadores até |
  |---|---|---|
  | Hoje (2 linhas) | 22,5 runs (~6,4 h) | 36 runs |
  | 4 linhas, sorteio igual | 44,6 runs (~12,6 h) | 73 runs |
  | 4 linhas, 50% da linha da classe | 22,5 runs (~6,4 h) | 36 runs |
  | 4 linhas, 40% da linha da classe | 27,9 runs (~7,9 h) | 45 runs |

  O "~33 runs" de "Obtenção" é de uma conta anterior; esta simulação segue as regras de hoje (`GearService.rollDefId`:
  slot ao acaso, depois a peça; 0,5% por mob).

### Números das classes novas (13/12)

O designer descreveu o kit e deixou os números comigo. Referência = o Lutador com os pontos no recomendado (mesmo nível,
mesmas peças da Torre 1). Regra pedida: **Mago** com menos vida e defesa e mais dano; **Guerreiro** com mais vida e
defesa e menos dano; **Arqueiro** com menos vida e defesa, mais dano e mais stamina.

| Classe | Atributos ★ | Vida | Defesa | Dano recebido | Recursos | Dano (1 alvo / grupo) | Vida efetiva |
|---|---|---|---|---|---|---|---|
| Lutador | Força, Vitalidade | 100 (+ Vitalidade) | 0 | 100% | 100 stamina, 100 mana | 1 / 1 | 1 |
| Guerreiro | Força, Defesa | 130 + 12 por nível | 10 | 100% | 100 / 100 | 0,84 / 1,26 | 1,9 |
| Mago | Inteligência, Sabedoria | 80 + 12 por nível | 0 | 115% | 100 stamina, 130 mana (5/s) | 1,11 / 1,21 | 0,7 |
| Arqueiro | Força, Destreza | 85 + 12 por nível | 0 | 110% | 130 stamina, 100 mana | 1,15 / 1,12 | 0,75 |

- A vida por nível dos três novos faz o papel da Vitalidade ★ do Lutador: eles põem os pontos em outros atributos e
  continuam aguentando as torres de cima.
- Ultimate: a mesma barra do Lutador (enche lutando). Teclas: 1, 2, 3 e 4 (controle: Y, R1, L2, L1), como o Lutador.
- O Guerreiro anda um pouco mais devagar (17; os outros 18).

### Guerreiro → Paladino

- **Papel:** tank. Combo de 3 cortes largos corpo a corpo (9, 9 e 15; o último empurra).
- **Arma:** Espada Média (Força 1, Defesa 2, Poder 5%) → Espada Longa (Força 1, Poder 10%). Valores Comum; o Raro é o
  dobro.

| Habilidade | O que faz | Custo | Recarga | Dano base |
|---|---|---|---|---|
| 1. Tempestade de Lâminas | 5 cortes à frente numa área larga (9 × 9), parado; o último empurra. Rajada de luas de aura vermelha e dourada | 30 stamina | 7 s | 4 × 6 + 14 = 38 |
| 2. Bastião Dourado | −40% de dano recebido por 6 s; aura de chama amarela translúcida | 40 mana | 15 s | — |
| 3. Investida Rubra | avanço de 16 studs atravessando os mobs, até 3 seguidos (4 s para emendar), depois a recarga; rastro de raios vermelhos | 15 stamina cada | 9 s | 14 em cada um no caminho |
| Ultimate: Juízo do Dragão | a Espada Colossal (34 studs, dracônica, translúcida, várias cores) cai do céu no alvo (até 24 studs) em 0,9 s e se crava no chão: raio 13, empurra e atordoa 1,5 s (chefão não) | barra | — | 110 |

### Mago → Arcanista

- **Papel:** dano mágico à distância. Combo de 3 orbes (14, 14 e 22 com área pequena; alcance 36).
- **Arma:** Orbe (Inteligência 1, Sabedoria 2, Poder 5%) → Cajado (Inteligência 1, Poder 10%).

| Habilidade | O que faz | Custo | Recarga | Dano base |
|---|---|---|---|---|
| 1. Feixe de Mana | feixe de 30 studs que atravessa: 6 pulsos em 1,5 s | 25 mana | 6 s | 6 × 12 = 72 |
| 2. Correntes de Mana | leque de 50° até 22 studs, até 5 alvos; atordoa 2 s (chefão não) | 20 mana | 10 s | 14 |
| 3. Proteção Mágica | escudo em si e nos aliados a até 16 studs: absorve 10 + 20% da vida máxima de cada um por 8 s | 35 mana | 14 s | — |
| Ultimate: Explosão Etérea | explosão no inimigo mais perto da mira (até 30 studs) em 1 s, raio 15 | barra | — | 130 |

### Arqueiro → Caçador

- **Papel:** dano físico à distância. Combo de 3 flechas (12, 12 e 19; alcance 40).
- **Arma:** Arco (Força 1, Destreza 2, Poder 5%) → Besta (Força 1, Poder 10%). Os dois na mão esquerda.

| Habilidade | O que faz | Custo | Recarga | Dano base |
|---|---|---|---|---|
| 1. Flecha Perfurante | flecha em chamas que atravessa todos numa linha de 45 studs | 30 stamina | 6 s | 34 |
| 2. Chuva de Flechas | chove flechas num círculo de raio 9 onde o mouse aponta (até 40 studs; no celular e no controle, o inimigo mais perto); dá para lançar parado, andando ou pulando, olhando para cima: 6 × 7 em 1,5 s | 35 stamina | 10 s | 42 |
| 3. Flecha Veloz | +30% de velocidade de movimento e de tiro por 6 s; aura espiritual de chamas verdes e azuis | 40 mana | 15 s | — |
| Ultimate: Flecha de Ícaro | salta 14 studs e fica parado no ar com asas; um arco espiritual gigante atira 5 flechas gigantes (área 5 cada) | barra | — | 5 × 30 = 150 |

### Aparência das armas das classes (13/12)

- As 6 armas aparecem na mão (a do Arqueiro na esquerda), modeladas no mesmo estilo dos ícones. Cada uma tem **runas
  na cor da torre** e um **brilho na cor da classe** (Guerreiro vermelho, Mago violeta, Arqueiro verde), os dois
  sempre acesos, e uma **aura de faíscas** na cor da classe. No Raro a pedra cresce e brilha e a aura fica mais forte.
  - Espada Média: lâmina dracônica com o fio aceso e guarda em asas. Espada Longa: guarda em cabeça de dragão com olhos
    acesos e sulco de runa.
  - Orbe: esfera acesa presa por garras, com dois aros. Cajado: lua crescente com o cristal aceso.
  - Arco: recurvo com folhas nas pontas e a corda acesa. Besta: com a seta acesa.
- Os efeitos das habilidades saem da ponta da arma (lâmina, orbe, flecha).
- Ícones próprios para as 12 habilidades e para as 6 armas (a mochila, o painel e a forja mostram a forma da arma).
- **Falta a aprovação do designer no jogo** (regra: aprovar a peça no avatar, não só na prévia).

### Lutador → Monge

- **Tema:** artes marciais e chi.
- **Papel:** linha de frente.
- **Scaling:** Força e Vitalidade.
- **Caminhos (Monge):** Punhos, Chi, Postura.
- **Kit do Lutador (3 habilidades + 1 ultimate, decidido pelo designer):**
  - **Palma de Ferro** (tecla 1 / Y): golpe forte à frente com empurrão. 30 de **stamina**, recarga 6 s.
  - **Foco Interior** (tecla 2 / R1): cura **12% da vida** e dá **+12% de dano por 6 s** (vale para todo golpe e
    habilidade; aura azul visível para o grupo). 50 de **mana**, recarga 10 s. A **mana é o limite**, não a
    recarga: com 100 de mana são 3 usos no ritmo máximo e cada +20 de mana (4 pontos de Sabedoria) dá mais 1.
  - **Chute Giratório** (tecla 3 / L2): acerta **todos em volta** (raio 7), 22 de dano e empurrão leve para longe.
    35 de **stamina**, recarga 8 s. Para quando o Lutador está cercado.
  - **Ultimate: Rajada de Cem Punhos** (tecla 4 / L1): 8 socos à frente em 1,6 s (7 × 10 + 20 = 90 de dano base, 3× a
    Palma; o último empurra). O Lutador fica **parado** durante a rajada (sem andar, atacar ou esquivar): risco em
    troca do dano. Feita para o boss.
- **Ultimate (regra geral):** gasta a **barra de ultimate** (0 a 100%), não stamina nem mana.
  - Enche **lutando**: causar 600 de dano enche a barra do zero; tomar 200 de dano também (ajuda a linha de
    frente). Vale para as duas coisas somadas. O dano da própria ultimate não enche a barra.
  - Referência no andar 1: ~1 ultimate por andar só batendo; ~2 durante o boss.
  - A barra **fica com o jogador ao morrer** e **zera ao entrar na torre** (carregar nos bonecos do lobby não vale).
  - HUD: ícone com a % de carga; dourado quando cheia.
- **Animações e efeitos dos golpes (decidido pelo designer, 12/12):** feitos por nós, sem pacote pago, no estilo anime
  e "bem chamativo". A 1ª versão (só os braços, faixa no chão) foi reprovada por ser fraca.
  - **Animações:** golpes de corpo inteiro (passo, agachada, ponta dos pés, salto no Chute). Enquanto o combo está
    aberto, a guarda fica por baixo, só do tronco para cima.
  - **Efeitos:** ondas de soco (anéis de choque) saindo do punho, estrela no impacto, riscos de velocidade, rastro nos
    punhos (no pé, no Chute) e carga antes da Palma e do Foco. Nos golpes pesados (Palma, gancho do combo, golpe final
    da Rajada) há também onda no chão com poeira. Na Rajada aparecem punhos fantasmas. Quem golpeia sente o peso nos
    pesados: a câmera abre, linhas na tela e uma pausa curta no impacto.
  - **Cores:** cada golpe tem uma cor dominante e uma de destaque (ART BIBLE: uma cor dominante por elemento), e a cor
    não depende da arma.
    - Combo: azul, rosa e amarelo (o gancho com destaque rosa).
    - Palma: amarelo com branco.
    - Chute: azul com rosa.
    - Foco: branco com amarelo.
    - Rajada (a ultimate): passa por todas, soco a soco (azul, rosa, amarelo, branco, lilás), e o golpe final sai
      amarelo com rosa.
  - **Sons (aprovados pelo designer, 12/12):** os primeiros sons do jogo.
    - **Soco que acerta = gravação real de soco**, seco e sem eco. Vem da biblioteca Pro Sound Effects, que o Roblox
      licenciou para todas as experiências (grátis, sem upload): soco em saco de pancada no jab, no direto e na Rajada;
      soco encorpado nos golpes pesados. Cada golpe tem 3 ou 4 versões, sorteadas sem repetir a anterior.
    - Duas versões feitas por nós foram reprovadas: a sintetizada "parecia bateria virtual" e a de camadas (pedras,
      sopro, eco por cima do soco) não soava como soco de verdade. **Regra:** som de impacto parte de gravação real; som
      mágico (habilidade) pode ser feito por nós. Sons de usuários da loja não: muitos foram tirados de outros jogos.
    - Feitos por nós (ficaram): o corte do ar dos socos e do Chute, a carga da Palma e da Rajada, e o Foco Interior
      inteiro (brilho que sobe e explosão de energia com sino e brilhinhos).
    - Combo: corte do ar e soco seco nos dois primeiros; corte mais grave e soco encorpado no gancho. Palma: energia
      subindo e soco encorpado. Chute: corte do ar de dois picos e soco encorpado mais agudo. Rajada: socos secos e
      curtos, carga e soco encorpado no golpe final.
    - Cada soco varia um pouco a altura. O equilíbrio é medido pelo volume que o ouvido percebe: o pesado é o mais forte,
      o corte do ar fica abaixo do soco. Quem está perto também ouve: o volume cai com a distância e some a 120 studs.
  - **Conferido com 2 jogadores (12/12):** quem está perto vê os efeitos (cores, rastros, punhos fantasmas, onda no
    chão) e ouve os sons dos golpes dos outros, na hora do golpe. A câmera, as linhas na tela e a pausa no impacto
    ficam só para quem golpeia.

## Morte e checkpoint

- Quem morre **não renasce sozinho**. Volta à vida só com:
  - um **item de renascimento** (dropável, bem raro); ou
  - o **checkpoint**: quando um sobrevivente passa pelo checkpoint do andar, todos os mortos do grupo renascem ali.
- O andar pode ser concluído com **apenas um jogador vivo**.
- Enquanto está morto, o jogador fica em **modo espectador**: a câmera segue um aliado vivo (com botão para trocar).
- **Todos morreram antes de concluir o andar (wipe):** gasta 1 vida do grupo e todos voltam ao **início do andar
  atual**. O labirinto **não muda** (mesmo layout); mobs e placas voltam ao estado inicial do andar.
  Sem vidas: game over (ver "Vidas").
  - *Validado no protótipo:* os mobs voltarem depois do wipe dá a sensação certa de desafio ("vou ter que me
    concentrar mais"). Sem isso, a segunda tentativa ficaria fácil e tediosa. **Manter.**
- **No checkpoint**, vida e mana voltam ao máximo antes do próximo andar.

## Lobby e loja

- O jogador **nasce no lobby**. A torre começa ao entrar no **portal**; quem entrar depois vai para o andar atual
  da run. Torre concluída ou game over: todos **voltam ao lobby**. *Em construção:* um portal por torre, várias runs
  por servidor (ver "Torre 2 e escolha de torre").
- **Loja** (balcão no lobby): o Gold é gasto aqui. Primeira versão:
  - **Poções** (consumíveis da conta, levadas para a run): **Vida** (recupera parte da vida máxima), **Stamina**
    (enche a stamina) e **Mana** (enche a mana). Usadas por **atalhos fixos** (teclas **E = Vida, R = Mana,
    T = Stamina**; botões na tela no celular), com recarga e limite de quantas guardar.
  - **Teclas (decisão do designer):** 1, 2, 3 = habilidades; 4 = ultimate; E, R, T = poções.
  - **Reset de atributos:** devolve todos os pontos para redistribuir; preço cresce com o nível.
  - **Vender equipamento** (aba Vender): peças do baú (as equipadas não aparecem), Comum 10 e Raro 50 Gold, **mais
    1/3 das tentativas de fortalecimento** na peça fortalecida (ver "Fortalecimento"; ex.: Gibão Comum +7 = 4.243).
    Peça Rara ou fortalecida pede um segundo clique para confirmar. **Peça com gema não é vendida** (decisão do
    designer): extraia a gema antes. Gemas e Removedores sobrando também são vendidos aqui, **a 10% do preço** (ver
    "Gemas").
  - **Gemas** (aba Gemas): gema Nv1 de cada um dos 6 atributos (1.000 Gold) e o Removedor Nv1 (100 Gold).
  - **Bússola** (aba Comprar; decisão do designer, 28/11, depois de se perder numa run): **500 Gold, compra única e
    permanente da conta** (vale para todos os personagens; ~1,1 a 1,25 torre completa, que rende ~400 a 450 Gold).
    Só na caverna da Torre 1 (a Torre 2 decide quando ganhar o visual novo): uma **faixa de direções no alto da tela**
    (N, NE, L, SE, S, SO, O, NO, deslizando com a câmera) com um marcador ◆ na direção da **próxima boca do caminho
    até o Portal da Dobra** (o jogo calcula o caminho pelas bocas, não em linha reta através da rocha; numa garganta,
    a ponta da frente; no andar 5, até a arena) e "Portal · N grutas" embaixo; fora da faixa, o marcador fica na
    ponta com uma setinha. Não mostra segredos nem ramos e não abre a passagem (os 80% de mobs continuam). Liga e
    desliga com **B** (Select no controle; tocar na faixa no celular). Opções descartadas: seta em linha reta
    (atravessa paredes e confunde), trilha de luz no chão (mais chamativa), consumível por run (500 por run custaria
    a run inteira), mostrador redondo com seta (o designer achou feio), seta 3D sobre o personagem (atrapalha a luta).
- **Forja** (bigorna no lobby, atrás da loja): fortalecimento e gemas (ver "Equipamentos > Forja").
- *Futuro:* escolha de torre e de personagem no lobby; mais itens de gameplay (lista em definição pelo designer).
- **Lobby 1 — Abismo de Áuren** (em construção; design em `lobby1-claude-code/`, plano por fases em
  `BRIEFING-LOBBY1.md`): caverna de ~600 × 600 studs centrada na origem, nave no eixo Z (spawn no Círculo Rúnico ao
  sul, +Z; Altar do Coração ao norte, −Z), Torre 1 a oeste (−X) e Torre 2 a leste (+X). Onde ficam os sistemas que
  já existiam (decisões do designer, 23/11/2026):
  - **Loja do Tanu e Forja de Cristal do Brokk: as duas no Mercado das Raízes**, a 36+ studs uma da outra (a
    distância medida para as duas janelas não abrirem juntas). Descartado: juntar tudo na Forja (duas janelas e dois
    NPCs num ponto só, mudança grande de código e do design da loja).
  - **Ariadne: de costas para a rocha da coluna L3, de braços cruzados e respirando (designer, 30/11/2026; a espera
    "enrola o fio" do Guia fica para depois)**; antes: **na Avenida das Colunas, entre as entradas das duas torres** (no caminho de todos; o jogador fala com
    ela em 5 das 9 etapas da missão). Descartados: o Acampamento dos Exploradores (fora do caminho) e o Altar, junto
    do Observador (~13 s do spawn). Em 28/11 o designer a mudou para o pé da coluna L3, ao lado do portão da Torre 2
    (21, −0,4, 11).
  - **Nomes dos lugares (designer, 28/11):** menores e só de perto, como os nomes dos NPCs (até 60 studs; antes eram
    vistos do mapa inteiro), numa fonte "medonha, abissal, sombria": **Grenze Gotisch** (gótica e legível; comparadas
    Creepster, que parece terror de desenho animado, Fantasy e Special Elite). Vale para os rótulos do place e as
    placas dos portais (Shared/PlaceLabel).
  - O Observador fica no Altar do Coração (design do lobby).
  - Blender e Tripo só entram na Fase 5 (peças principais); as Fases 1 a 4 usam só o Studio.
  - *Implementado (Fase 1, blockout):* tempos medidos a partir do Círculo Rúnico, a 16 studs/s: portais ~6 s, topo do
    altar ~13,7 s, Tanu ~5,6 s, Forja ~8,1 s, Observador ~9,2 s; nada obrigatório passa de 15 s (o Lutador anda a 18).
    As quatro áreas de roleplay ficam nos cantos, como no mapa (decisão do designer: não aproximar da nave; Arquivo ~19
    s e Lago ~15 s, opcionais). Spawn, portais, loja, forja e NPCs já estão nesses lugares. A área de treino (só
    desenvolvimento) fica no vão entre a entrada da Torre 1 e o Acampamento, fora da vista do spawn.
  - *Implementado (Fase 2, caverna em Terrain):* casca de Rock, Slate e Basalt com paredes irregulares que se curvam
    no alto, teto de ~120 (paredes) a ~150 (centro), saliências das Galerias Altas a 36 de altura (oeste, leste e
    cantos do norte, com rampas de rocha a partir do Acampamento e do Mercado), os rochedos das duas torres separando
    as áreas de roleplay, monte escuro atrás do altar e buraco no teto sobre o Coração (poço falso de ~150 de altura
    com um ponto de luz ciano no alto). Piso de Áuren só na avenida: lajes com material molhado próprio
    (`PisoDeAuren`), algumas faltando. Lago Espelhado com água do Terrain parada e reflexiva; a Cascata do Abismo cai
    da saliência norte. Os tempos de caminhada não mudaram; Arquivo e Lago ficaram em ~15 s.
  - *Implementado (Fase 3, iluminação):* meia-noite, Atmosphere, Bloom e ColorCorrection do briefing, com o ambiente
    mais claro que os valores iniciais (75, 62, 105 / 55, 46, 82 e exposição +0,8): com 24, 20, 34 a rocha ficava
    preta e só as luzes apareciam. Sem estrelas nem lua (o céu vazava por trás do teto). Quatro camadas: feixe ciano
    (o poço sobre o Coração é o ponto mais claro), cristais roxos (o Coração, as entradas das torres, a Forja de
    Cristal), ouro de Áuren (lanternas no Círculo Rúnico e na banca do Tanu, a fogueira do Acampamento, braseiros nas
    Galerias) e o reflexo do Piso de Áuren. 13 luzes no total.
  - **Iluminação das torres:** o Lighting do Roblox vale para o mundo inteiro; a iluminação troca no cliente
    conforme o lugar, e a torre continua com a luz de dia de antes do Lobby 1 (sem isso, os andares ficariam escuros
    demais para jogar). A iluminação de cada torre fica para quando elas ganharem arte própria.
  - *Implementado (Fase 4, formações de rocha):* malhas low-poly facetadas feitas por código (o gerador do Studio não
    roda pelo MCP; decisão do designer: código em vez do Assistente ou do Tripo), 14 variações num asset só: 442 Presas
    do Teto (mais densas e maiores perto das paredes, fora do buraco do feixe), 14 Gotas da Fenda com cristal Neon roxo
    no teto da avenida perto do altar, 70 Agulhas de Pedra (entre as colunas e nas bordas) e 45 Rochedos Caídos
    (entulho na beira da nave e nas bordas). Nada fica na avenida, nos arcos, no cruzamento das torres, nas rampas das
    Galerias nem perto da loja, da forja, dos NPCs e dos bonecos de treino. As formações são um pouco mais claras que a
    rocha da caverna (com a mesma cor, sumiam contra ela).
  - **Padrão de beleza do jogo inteiro (decisão do designer, 24/11/2026):** vale para TUDO o que for construído
    (lobbies, torres, andares, props), não só o Lobby 1. Origem: o designer achou a primeira versão "antiga, apagada,
    fosca" e trouxe o vídeo "Roblox Studio - Building Tutorial | Environmental Art" (BONES); o resultado aprovado foi
    "exatamente o que eu queria". As regras:
    - materiais PBR estilizados do pacote do vídeo no MaterialService (override dos materiais do Terrain), com a cor
      do material clara: a textura dá a cor;
    - pintura por inclinação: musgo/grama no topo, rocha nas paredes, terra e lama perto da água;
    - rochas do pacote grandes no pé das paredes e dos barrancos, em camadas, giradas, sem repetir a mesma lado a lado
      e enterradas; plantas sempre em grupos;
    - nada de pedra com forma geométrica perfeita: colunas em tambores lascados e desalinhados, degraus de pedras
      soltas com bordas gastas, base de pilar = rocha de verdade;
    - Atmosphere e ColorCorrection que misturam as cores sem supersaturar; luzes moderadas (o designer achou Bloom
      1,2 / saturação 0,35 fortes demais).
    - Descartado: as Colunas Engolidas no Tripo (as feitas por código ficaram melhores, decisão do designer).
  - *Implementado (passe visual, depois da Fase 4):* materiais PBR do pacote no Terrain, rochas e plantas do pacote
    (421 rochas, 900 plantas; spawn, portais, loja, forja, NPCs, treino, avenida e altar ficam livres), as 12 Colunas
    do Salão em pedra lavrada (8 tambores, faixas de ouro amassado, capitel e ábaco lascados, base de rocha do pacote),
    os 6 arcos em blocos e a escada e a plataforma do altar em pedras soltas (os degraus antigos ficam invisíveis, só
    como chão: o pé do personagem não mudou de altura). Pacote de assets: BONES / autores no Sketchfab (créditos no
    vídeo), usado com a permissão do designer.
  - **Ordem para terminar o lobby (decisão do designer, 25/11/2026):** primeiro o que se vê do spawn (Coração do
    Abismo, Feixe Ascendente, Anéis Rúnicos, entradas das torres com o Vigia do Sol e as Estelas), depois cada área de
    roleplay completa, uma por vez. Pedra, cristal e ruína por código; peças orgânicas (raízes, tenda, baú, Forja)
    no **Blender** pelo MCP. Primeiro NPC do Tripo: o Observador (26/11/2026), que substituiu a réplica do modelo
    grátis feita no Blender.
  - **Tripo só para personagens (decisão do designer, 26/11/2026):** NPCs do lobby, chefões e mobs, no plano pago do
    designer. Estruturas, áreas de roleplay e props NÃO usam o Tripo (por enquanto): código + Blender. Mobs não se
    repetem entre torres: um conjunto para a Torre 1 e outro para a Torre 2. Exceção aprovada no mesmo dia (teste
    "Tripo + Blender"): os prédios da Loja do Tanu e da Forja de Cristal, gerados no Tripo e completados no Blender
    (morro de grama atrás, no estilo das tocas do Hobbit, e os cristais separados para brilhar).
  - **Áreas de roleplay (decisões do designer, 29/11/2026):** uma por vez, cada uma aprovada antes da próxima, na
    ordem Arquivo Soterrado → Acampamento dos Exploradores → Lago Espelhado (sem o sistema do Espelho, que fica para
    depois) → Galerias Altas → Túnel dos Ecos. Peças principais por código; enchimento pequeno no **"misto"**:
    modelos CC0 da Poly Pizza, separados por papel e recoloridos para a paleta do jogo. Arquivo Soterrado: Estante dos
    Poceiros (8 nichos das Tábuas), estantes de pedra (uma quebrada, uma tombada), 3 mesas de leitura com bancos onde
    se senta, trecho do Piso de Áuren e 4 Lanternas de Áuren que qualquer um acende e apaga (vale para todos). Sem
    grama no chão do Arquivo (designer).
    **Acampamento dos Exploradores (29/11):** fogueira que qualquer um acende e apaga (vale para todos; chamas de
    partículas com fumaça e brasas: a chama de malha estilizada foi reprovada pelo designer), 2 troncos e 2
    pedras para sentar em volta, 4 tendas de lona com assento na entrada, mesa de mapas com caixas, barris, mochilas,
    picaretas, sacos e panela, e o **Quadro de Avisos** com **avisos fixos da história** (o jogador só lê; texto livre
    exigiria o filtro de texto do Roblox): 9 bilhetes de exploradores em três temas (procurar grupo, recados,
    encontros), textos aprovados pelo designer. Descartados: recados dos jogadores escolhidos de uma lista e o misto
    dos dois; braseiros (por enquanto). Sons das áreas ficam para uma etapa só, no fim (decisão do designer).
    **Lago Espelhado (29/11; "cachoeira e lago bem realistas e bonitos"):** contorno orgânico com enseadas, prainha de
    areia do lado de quem chega e duas ilhotas; a Cascata do Abismo sai de uma boca no paredão da saliência norte e cai
    num poço fundo (lâmina em camadas com espuma, gotas, névoa e anéis; um filete fino ao lado); a água tem **brilho
    vindo do fundo** (drusas de cristal ciano submersas e luz debaixo d'água; superfície ainda espelhada); pedras e um
    tronco para sentar na prainha, olhando a queda; **plantas que brilham** (brotos e cogumelos ciano) na margem e nas
    ilhotas; **vaga-lumes** sobre a água. **Poço de Calor só visual** (lava borbulhando com vapor, sem dano: o lobby é
    seguro). Descartados: água escura só espelhada (vira um buraco preto de longe), turquesa clara, lava que queima e o
    píer de madeira. O espaço atrás da queda fica para o Túnel dos Ecos; o Espelho do Lago fica para depois.
    **Galerias Altas (29/11):** 10 casas partidas de Áuren nas saliências (oeste, leste e cantos do norte); **4 com
    interior** (cama, mesa, banquinhos, lanterna que acende, caixas) e **porta que qualquer um abre** (vale para
    todos); as outras em ruína (uma com a porta entupida de entulho). Duas casas mais altas, numa plataforma de pedra
    com **escada de madeira**; **ponte de corda** ligando as saliências do norte por trás do altar; **Braseiros de
    Áuren** que acendem (nas rampas, nas cabeceiras da ponte e no meio das saliências); **mirantes com banco** olhando
    a nave. Descartados: todas as casas por dentro (repetitivo e pesado no celular), só fachadas, porta que abre só
    para quem clicou.
    **Túnel dos Ecos (29/11):** passagem secreta de ~440 studs (~27 s andando) da gruta atrás da Cascata do Abismo
    (chega-se por **pedras de pisar** encostadas no paredão, escondidas pela queda) até o Arquivo Soterrado, por dentro
    da rocha atrás do altar. No meio, a **Parede dos Nomes**: os poceiros que a terra levou, gravados na pedra, com o
    Tomé da Tábua 4 ("escrevemos o nome dele na parede, onde a luz não chega"); qualquer um lê pelo prompt, nada é salvo;
    velas no degrau e uma picareta encostada. Saída no Arquivo por uma **estante de pedra que gira** (atrás da Estante
    dos Poceiros; abre pelos dois lados, para todos, e fecha sozinha). **Cristais que acendem** quando qualquer jogador
    passa perto e apagam devagar (fica o rastro de quem passou), **Musgo-Lume** e **gotas** pingando do teto com poças;
    **restos dos poceiros**: escoras de madeira, trilhos, carrinho tombado, picareta, caixa e barril. Descartados: um
    colecionável salvo na conta (pediria salvamento v12), inscrição de tema novo, sala do meio com banco, fenda sempre
    aberta, parede que só abre por dentro, chegar nadando e entrar pela boca da cascata.
  - **Mercado das Raízes em "L" (decisão do designer, 26/11/2026):** as bancas saíram; no canto sudeste ficam só os
    dois prédios: a Loja do Tanu no lado leste, de frente para o meio do Mercado, e a Forja de Cristal no lado sul, de
    costas para a rampa das Galerias Altas e de frente para quem vem do spawn (olhando para a Forja, a Loja fica à
    esquerda). A loja e a forja de verdade (balcão, bigorna, Tanu e Brokk) ficam na frente dos prédios, a 59 studs uma
    da outra. Ficaram mais longe do spawn (em linha reta, a 16 studs/s): loja ~12,6 s (era ~5,6) e forja ~12 s (era
    ~8,1), ainda dentro de "nada obrigatório passa de 15 s"; para quem compra poção entre as runs, ~7 s a mais por ida.
    Descartado: manter a loja numa banca perto da entrada.
  - *Implementado (Coração do Abismo):* cristal de ~60 studs (46 × 1,3: o designer pediu 30% maior, do spawn ele
    parecia pequeno perto das artes) com 3 cristais médios e 11 pequenos em volta, sobre pedestal redondo de pedra
    lavrada; faces em três tons de violeta (estilo gema pintada). Duas fitas de ouro de Áuren com runas inclinadas em
    volta (os Anéis Rúnicos; o giro entra na Fase 7) e o Feixe Ascendente ciano do buraco do teto até a ponta.
  - *Implementado (entradas das torres, modeladas no Blender):* **Torre 1 (Caverna das Profundezas)**: a Fenda,
    boca de rocha natural que sobe em zigue-zague até virar rachadura, com os Veios da Fenda (raios roxos que
    brilham na rocha), cristais na boca e um túnel curto e curvo com brilho roxo no fundo. **Torre 2 (Ruínas
    Subterrâneas)**: o Portal do Vigia do Sol, fachada de pedra lavrada com pilares de runas solares de ouro, lintel
    com runas e canto quebrado, um nicho oval vazio no meio, porta em arco com grade de ferro meio erguida e
    corredor com brilho laranja; as quatro Estelas Solares na frente. Os portais no chão não mudaram.
  - **Sem rosto no Vigia do Sol (decisão do designer, 26/11/2026):** o monólito do briefing tinha um rosto de pedra
    (olhos fechados, que abriam depois da Torre 1). Foram testados um rosto sereno e uma caveira; o designer não gostou
    dos dois e pediu o nicho sem nada. Com isso, o estado por jogador "olhos fechados/abertos" do Vigia deixa de
    existir; continua o das runas (apagadas até vencer a Torre 1) e o do Feixe Ascendente. Descartado também: usar a
    referência da caveira com viseira e ganchos (é o mascote de uma banda: personagem de terceiros).
  - **Luz da caverna (bug corrigido):** caverna fechada não recebe luz do céu; a luz de fundo fica toda no Ambient.
    Antes, o Roblox apagava a luz do céu só perto da câmera, depois de alguns segundos: escurecia em volta do jogador.

## Equipamentos, fortalecimento e gemas (decidido pelo designer; etapas 1 a 3 construídas)

*Implementado (etapa 1):* catálogo da Torre 1, baú da conta (50), 7 slots, equipar/trocar no lobby (painel
Personagem > Equipamento), atributos e Poder do equipamento no combate, item garantido do chefe, drop dos mobs, aviso
de item novo e venda na loja.
*Implementado (etapa 2):* Forja no lobby com o fortalecimento +1 a +10 (sem itens de bênção, adiados).
*Implementado (etapa 3):* gemas. Gema Nv1 e Removedor Nv1 na loja; incrustar, extrair e fundir na Forja. As gemas Nv2
a Nv5 só caem nas torres 5+ (ainda não existem); a fusão foi testada com o DevService.

### O que o equipamento dá
- **Pontos nos 7 atributos** (os mesmos do personagem), somados aos pontos distribuídos. As fórmulas não mudam e a
  especialização sai do ★ da classe: um atributo de scaling vale 1,5× também quando vem do equipamento.
  - Ex.: Colar Arcano (+4 INT, +1 SAB): o Mago (INT ★) ganha +12% de dano mágico; o Sacerdote (INT comum) ganha +8% e
    só +5 de mana. Serve aos dois, rende mais para quem foi feito.
- **Atributos FIXOS** por modelo e raridade (sem sorteio no drop): fácil comparar e passar entre personagens.
- **Sorte só nos acessórios** (Pulseira e Colar): a Sorte mexe na economia de drops.

### Slots (7) e linhas
- **Arma, Capacete, Armadura, Calças, Botas, Pulseira e Colar.** Cada peça leva **1 gema**.
- Armaduras e acessórios servem a **qualquer classe** (a escolha é pelos atributos). **Armas são presas à classe.**
- A Armadura é a peça grande (mais pontos); os acessórios são os menores.
- **Linhas** (o "scaling" de cada peça):

| Linha | Atributos | Feita para |
|---|---|---|
| Guardião | Defesa ++, Vitalidade + | tanks |
| Combatente | Força ++, Vitalidade + | corpo a corpo (Lutador) |
| Ágil | Força ++, Destreza + | golpes rápidos, muita stamina |
| Arcano | Inteligência ++, Sabedoria + | dano mágico |
| Sagrado | Sabedoria ++, Vitalidade + | cura e suporte |

- **Referência de força** (números finais em `Balance`, ajustados no playtest): um conjunto completo Comum ≈ metade
  dos pontos do nível 10 (~14); um conjunto Raro ≈ os 27 pontos do nível 10.
- **Raridades:** **Comum** (cinza) e **Raro** (azul, o DOBRO dos pontos e do Poder do Comum) na Torre 1 Normal.
  **Épico** e **Lendário** vêm com os modos Avançado/Pesadelo (torres 6 a 10) e a fabricação da Forja; entram no
  código junto com esses modos (decisão do designer).
  - **Escala linear (decisão do designer):** Comum ×1, Raro ×2, **Épico ×3**, **Lendário ×4** nos pontos e no Poder
    (cada raridade soma "mais um Comum"). O fortalecimento multiplica por cima (+10 = o dobro da peça).
  - Efeito (mesmo exemplo de "Armas": Lutador nível 10, conjunto Combatente + Soco Inglês): Comum +29% de dano, Raro
    +61%, Épico +96%, Lendário +135%. Cada degrau dá um salto parecido: +25%, +22% e +20% de dano sobre a raridade
    anterior. Vida: 270 / 310 / 350 / 390 (230 sem nada). Lendário +10: conjunto = 4× os pontos do personagem, Poder do
    Soco Inglês 80%.
  - Um Épico +0 (×3) fica abaixo de um Raro +7 (×3,4); a transferência na mesma torre leva o + junto, então trocar
    de raridade nunca perde o fortalecimento.
  - Descartados: ×1,5 depois do Raro (1/2/3/4,5: Lendário +155%, 30% sobre o Épico) e dobrar a cada degrau
    (1/2/4/8: Lendário +323%, e o Lendário +10 valeria 8,3× os pontos do personagem; subir de nível quase deixaria
    de importar).
- **Pontos por slot** (Comum / Raro): Arma = Poder + 1 a 3 pts / dobro; Capacete 2 / 4; Armadura 3 / 6; Calças 2 / 4;
  Botas 2 / 4; Pulseira e Colar 2 / 4 (metade da linha, metade Sorte). Conjunto completo: ~14 / ~28.

### Armas
- A arma dá **Poder** (+% no dano do tipo dela: físico nas luvas, mágico num cajado) + atributos próprios.
  O Poder multiplica o dano final (como o bônus do Foco Interior):
  `Dano = Base × (1 + 0,02 × Atributo × M) × (1 + Poder)`.
- **Padrão: 3 armas por classe.**
  - **Inicial:** todo personagem da classe começa com ela.
  - **Intermediária:** evolução do mid-game.
  - **Avançada:** late-game, só para a **classe avançada**.

| Classe primária | Arma inicial | Arma intermediária | Classe avançada | Arma avançada |
|---|---|---|---|---|
| Mago | Orbe | Cajado | Arcanista | Grimório |
| Bruxo | Varinha Mágica | Lanterna Mágica | Necromante | Foice Mágica |
| Soldado | Submetralhadora | Rifle | Pistoleiro | Pistola Dupla (uma em cada mão) |
| Engenheiro | Espingarda de Cano Duplo | Mochila Drone | Ciborgue | Rifle de Energia |
| Arqueiro | Arco | Besta | Caçador | Tomahawks (um em cada mão) |
| Assassino | Espada Curta | Adagas | Ninja | Katana |
| Lutador | Luvas | Soco Inglês | Monge | Manoplas |
| Curandeiro | Talismã | Cetro | Sacerdote | Pergaminho |
| Guerreiro | Espada Média | Espada Longa (Greatsword) | Paladino | Espada e Escudo |
| — | — | — | Berserker | Machado Grande |

- **Berserker:** classe única **avançada**, obtida por outros meios (a definir pelo designer).
- **Lutador:** Luvas (Força + Destreza, sustentação) → Soco Inglês (mais Poder, dano) → Manoplas (Monge).
- *Futuro:* o tipo de arma define o conjunto de habilidades (ex.: Orbe, Cajado e Grimório do Mago, em
  [Ideias.md](Ideias.md)).

### Catálogo da Torre 1 (Lutador; valores Comum, o Raro é o dobro)

Nomes base; no jogo cada peça leva a marca da torre: "Faixa do Combatente de Osso", "Luvas de Osso" (ver "Mundo e
temas").

| Slot | Combatente (FOR ++, VIT +) | Guardião (DEF ++, VIT +) |
|---|---|---|
| Capacete | Faixa do Combatente: +2 FOR | Elmo do Guardião: +2 DEF |
| Armadura | Gibão do Combatente: +2 FOR, +1 VIT | Couraça do Guardião: +2 DEF, +1 VIT |
| Calças | Calças do Combatente: +1 FOR, +1 VIT | Perneiras do Guardião: +1 DEF, +1 VIT |
| Botas | Botas do Combatente: +1 FOR, +1 VIT | Botas do Guardião: +1 DEF, +1 VIT |
| Pulseira | Pulseira do Combatente: +1 FOR, +1 SOR | Pulseira do Guardião: +1 DEF, +1 SOR |
| Colar | Colar do Combatente: +1 VIT, +1 SOR | Colar do Guardião: +1 VIT, +1 SOR |
| **Conjunto** | **+7 FOR, +4 VIT, +2 SOR** | **+7 DEF, +4 VIT, +2 SOR** |

| Arma (Lutador) | Comum | Raro | Perfil |
|---|---|---|---|
| Luvas | Poder +5%, +1 FOR, +2 DES | Poder +10%, +2 FOR, +4 DES | sustentação (+10 de stamina) |
| Soco Inglês | Poder +10%, +1 FOR | Poder +20%, +2 FOR | dano (~5% a mais) |

- Pelo padrão de 3 armas, as **Luvas são a arma inicial** (todo Lutador começa com as Luvas de Osso Comuns) e o
  **Soco Inglês é a intermediária** (mid-game). *Protótipo:* enquanto a Torre 1 for a única torre, o Soco Inglês
  também cai nela (decisão do designer), para testar uma segunda arma.

- **Aparência das peças (08/12, aprovada; ART BIBLE seção 7):** low poly gordinho, no mesmo acabamento dos ícones
  (`scripts/blender/equipamentos.py`). Cada peça tem **uma forma só**; a torre e a raridade mudam as cores e os
  detalhes. Torre 1 "de Osso": couro, osso marfim e obsidiana roxa (nós dos dedos em placas de osso). Torre 2 "de
  Cristal": tecido azul, prata e lascas de cristal ciano. **Raro:** as pedras brilham e ficam um pouco maiores, e os
  arremates (faixa do pulso, tiras do cabo) viram ouro; no jogo, com brilho de verdade (Neon e luz fraca). Armas do
  Lutador no desenho "couro e osso" (luva de couro com placas nos nós; soco inglês com cabo enrolado). Descartados:
  manopla robusta (punho fechado, carapaça e presas) e mágica (faixas, obsidiana que flutua). Prévias em
  `lobby1-claude-code/art-direction/previas/`. **No corpo** (aprovado no jogo, 08/12): a luva substitui a mão do
  avatar (polegar para a frente; nós, placa e pedra para fora do corpo); o soco inglês fica na lateral de fora do
  punho, com os anéis à mostra e as pedras embaixo, viradas para o golpe (deitado na ponta dos dedos parecia uma
  bandeja). Tamanho: o atual (luva ~30% maior que a mão; testados +15% e +30% nas duas armas, recusados).
  **Depois, ainda em 08/12, o designer achou o desenho da luva e do soco inglês feio no jogo: os dois serão
  redesenhados** (a regra de torres e raridade continua). E o encaixe tem de servir para qualquer avatar: medido numa
  bancada com 7 pacotes de corpo, a mão R15 varia demais (Bloco 0,98 × 0,33 × 1,03; Chibi 0,24 × 1,91 × 0,18;
  Pinguim é nadadeira) e até o GripAttachment vem girado em alguns. Encaixar pela caixa da mão (o jeito de hoje) deixa a
  luva minúscula no Bloco e gigante no Chibi; o caminho em teste é prender pela junta do pulso e medir pelo antebraço.

- **Só a arma aparece no corpo (decisão do designer, 12/12, depois das botas):** capacete, armadura, calças, botas e
  acessórios dão os atributos, mas o personagem continua com a aparência do avatar do jogador. O foco visual é a arma
  (tamanho, ângulo e desenho novos, a partir de referências novas: o desenho atual da luva e do soco foi reprovado).
  As botas abaixo ficaram prontas, mas saíram do corpo; o capacete e o resto da Fase 5 foram abandonados.
  **Armas escolhidas (12/12, vistas no avatar):** o punho fica SEMPRE fechado, simulando um soco (ajuda as animações
  de golpe). Cada arma = punho fechado no lugar da mão + braçal no antebraço. Luvas = **manopla rúnica** (barra com
  espinhos nos nós dos dedos, pedra num aro no dorso, braçal em sino com espinhos na borda); Soco Inglês = **soco de
  anéis** (punho enfaixado, um anel grosso em cada dedo, barra com tachas na face do golpe, pedra na ponta). Tamanho:
  o das prévias escolhidas (escala do punho 1,42 na manopla e 1,22 no soco, no `equipamentos.py`). A regra de torres
  (marca) e raridade (Raro brilha) continua.
- **Encaixe universal (12/12, aprovado pelo designer):** **a peça se adapta ao avatar**, nunca o contrário: o jogo
  não muda as proporções do corpo do jogador nem apaga acessórios dele.
  1. **Sem slots novos:** as categorias de encaixe são partes visuais dos 7 slots que já existem. Arma Luvas = 2 luvas;
     Botas = bota e cano em cada pé; Armadura = peitoral + 2 ombreiras; Capacete = elmo. A capa fica reservada (não há slot) e o save
     não muda.
  2. **A prova de conceito usa a luva de hoje** (o redesenho vem depois, já no padrão novo).
  3. **A luva continua substituindo a mão** do avatar (a mão fica invisível e volta quando a luva sai).
  4. As configurações de avatar do place (corpo, escala, acessórios) são medidas antes de decidir qualquer limite.
  5. **Sem espelho de aparência:** só uma chave por jogador "mostrar peças" (a arma aparece sempre).
  A peça prende numa junta do corpo (a luva no pulso) e cresce ou diminui com uma medida do corpo (a luva, com a
  grossura do antebraço), dentro de limites. Fora deles a peça não aparece, o avatar fica como é e o bônus continua
  valendo (o painel avisa). Acessório do avatar que bate na peça (ex.: um anel na mão) some só enquanto ela estiver
  equipada.
  - **Limites da luva (12/12, bancada de 12 corpos, aprovado pelo designer):** a luva acompanha o corpo de 0,35× a
    1,6× a referência; entre 0,25× e 0,35× (ou 1,6× e 2,2×) fica presa no limite; fora disso não aparece. Medido: o
    avatar do designer e as escalas dele de 0,70× a 1,13×; os pacotes do catálogo de 0,36× (MulherUrbana) a 1,17×
    (Bloco). Com o mínimo antigo (0,6×) a luva parecia de boxe nos corpos finos (Chibi, AnimeSlender, Devin) e a
    MulherUrbana ficava sem luva; com 0,35× os 12 corpos usam a luva na proporção do braço.
  - **Soco inglês (12/12, mesma bancada, aprovado):** os mesmos limites da luva (uma regra só para as peças da mão).
    O soco cresce com a espessura da mão (frente para trás): medido de 0,41× (AnimeSlender) a 1,29× (Bloco). O Chibi
    (0,22×) fica sem soco, com o aviso no painel: a caixa da mão dele tem 1,95 de altura com o meio abaixo do chão, e o
    soco flutuaria onde não há mão. Em mãos que pendem inclinadas, o soco fica até 0,1 stud afastado (o ponto sai da
    face da caixa da mão); no redesenho das peças, prender no ponto da palma (Grip, que todo R15 tem).
  - **Botas (12/12, Fase 5, aprovadas pelo designer):** cada pé leva duas partes: a **bota** substitui o pé (o pé e o
    calçado do avatar somem enquanto ela estiver equipada) e o **cano** fica em volta da canela. As duas crescem
    **por eixo**, não por igual: a bota segue a largura da canela, a altura do tornozelo até o chão e o comprimento do
    pé (a sola fica sempre no chão); o cano segue a largura e a profundidade da canela. O cano é um oval quase quadrado:
    com a elipse, as quinas das canelas "quadradas" furavam o couro.
    Desenhos escolhidos entre duas variações de cada: **Botas do Combatente** = o ícone "Botas" vestido (couro, dobra
    clara em cima, faixa com a pedra na frente do cano); **Botas do Guardião** = grevas (greva grande de osso na frente
    da canela com tachas nos cantos, biqueira de osso, sola mais grossa). Descartados: Combatente com tiras cruzadas e
    caneleira; Guardião de anéis de osso empilhados com espinhos.
    Limites: cada eixo vai de 0,35× a **2,0×** (preso no limite entre 0,25× e 0,35× ou 2,0× e 2,2×; fora disso a bota
    não aparece). O máximo é maior que o da mão porque a altura do pé varia muito: o Grande mede 1,83× no pé esquerdo
    e o Esbelto 1,64×; com 1,6× a sola deles flutuava. Bancada de 12 corpos, nas duas botas: 10 corpos ok com a sola
    no chão; o Pinguim fica com o cano preso no mínimo (0,34× → 0,35×); o Chibi fica sem botas (o pé dele tem 0,19× de
    altura e 0,10× de comprimento), com o bônus valendo e o aviso no painel. Pernas muito juntas (MulherUrbana,
    Músculo, Bloco) encostam uma bota na outra.

- Efeito num Lutador nível 10 (14 FOR, 13 VIT, 230 de vida sem nada): Combatente Comum + Soco Comum = **+29% de
  dano**, 270 de vida; Combatente Raro + Soco Raro = **+61% de dano**, 310 de vida; Guardião Raro + Luvas Raras =
  +15% de dano, 310 de vida e **−26% de dano recebido**.
- Ágil, Arcano e Sagrado entram com as classes que usam essas linhas.

### Obtenção
- **Boss:** **1 item garantido por jogador** (loot individual). **35% de ser Raro** (com a regra de achados da Sorte:
  maior Sorte do grupo por perto); senão Comum.
  - **Quem tem direito (decisão do designer):** quem entrou na run **antes do andar do chefe**. Quem entra (ou volta
    pelo portal) já no andar 5 não ganha o item, **nem o XP e o Gold do chefe**, e a Sorte dele não conta no sorteio
    do Raro (fecha a brecha de sair, vestir peças de Sorte no lobby e voltar só para o chefe). Quem está parado no
    lobby também não ganha nada do chefe.
- **Mobs:** **0,5% por mob** (com a Sorte), sempre Comum. Cada participante perto do mob tem o seu sorteio (loot
  individual). A torre atual tem mais mobs que a estimativa (andar 1 com ~16-18, andar 5 com 30; ~110 por run):
  ~0,55 item de mob por run jogando solo.
- O slot e a linha são sorteados; **armas só da classe do personagem**. Nível mínimo dos itens da Torre 1: 1.
- Ritmo esperado: ~1,3 item por run; 1º Raro por volta da 3ª run; conjunto Comum completo de uma linha ~33 runs;
  conjunto Raro completo ~100 runs (~30 h). Misturar linhas e raridades é o normal no caminho.
- **Baús** (futuro, com as salas secretas da Sorte).
- **Fabricação na Forja** (futuro): receitas e fragmentos que caem em torres específicas nos modos **Avançado e
  Pesadelo**.

### Dono: conta + personagem
- Os itens ficam no **baú da CONTA** (como o Gold), com **50 espaços** (equipados não contam). Cada personagem tem os
  seus 7 slots e equipa a partir do baú.
- Um item equipado fica **em uso** por um personagem; equipar em outro tira do primeiro (exceto a arma, que não pode
  deixar o outro personagem sem arma).
- **Slot de arma nunca fica vazio (decisão do designer):** a arma só é trocada por outra, nunca tirada. A arma inicial
  só pode ser vendida depois de trocada.
- **Baú cheio (50/50):** não dá para tirar uma peça (ela não teria onde ficar); trocar continua permitido.
- **Nível mínimo** em cada item (o da torre em que cai): um personagem novo não herda o equipamento do fim de jogo.
- **Trocar equipamento só no lobby.** Na run, o item que cai vai para o baú (evita trocar para peças de Sorte na hora
  do drop).
- **Item sobrando:** vende na loja (Comum 10 Gold, Raro 50 Gold) ou **destrói arrastando para fora da mochila**
  (decisão do designer). Destruir pede confirmação, vale também dentro da torre (para abrir espaço antes do chefe) e
  aceita a peça fortalecida (o aviso diz quanto ela vale na loja); a peça com gema não (extraia antes). Uma pilha de gemas ou
  Removedores some inteira (é o que libera o espaço do baú). *Implementado:* "fora" = fora da janela Personagem
  inteira (soltar em cima do personagem não destrói nada); no celular, segurar a célula um instante antes de arrastar
  (arrastar logo de cara rola a mochila).
  - Descartados: destruir a peça com gema junto com a gema; destruir uma unidade da pilha por vez.
- **Baú cheio:** o drop vira Gold (preço de venda), com aviso que explica como liberar espaço (vender ou destruir). O
  aviso também aparece **ao entrar na torre e ao chegar no andar do chefe** com o baú cheio, antes de o drop se perder.
- **Interface nova (designer, 30/11/2026; documento `docs/# Ascending Labyrinths RPG — HUD.md`, MMORPG clássico / dark
  fantasy, sobre uma imagem de referência; "adapte para o nosso"):** em etapas, cada uma aprovada antes da próxima: HUD
  permanente → janela Personagem → mochila → minimapa e mapa → loja, forja e telas menores → polimento. Decisões: UMA
  janela de Personagem (personagem com círculo mágico e os 7 slots, faixa de Vida, Stamina, Mana, Dano, Defesa e
  Crítico embaixo dele, mochila ao lado; "Distribuir pontos" continua); um botão só, "Personagem", no menu lateral, e
  um botão e janela de **Missões** (etapas feitas, a atual e quantas faltam; tecla J); Configurações e Sair ficam para
  quando existirem sons e a regra de sair da run. **Mapa:** completo no lobby (sem o Túnel dos Ecos); na torre, só as
  grutas já visitadas, com a Bússola como marca no anel do minimapa para quem comprou. Lista de jogadores do Roblox
  escondida. **Letras (30/11):** Grenze Gotisch Bold com acabamento de metal nos títulos, itens, missões, chefes, NPCs,
  avisos, nome do lugar e nível; Garamond nas descrições, objetivos e números. Descartados: a Hellshunx (licença de jogo
  US$ 790 e o Roblox não aceita fonte própria), Pirata One, UnifrakturCook, New Rocker e Metal Mania (virariam imagem). *Etapa 2 feita (30/11):* painel do jogador (sem os atributos), menu, rastreador e janela de missões, barra de
  ações, barra do chefe, avisos e botões de toque próprios. *Etapa 3 feita (30/11, aguardando aprovação):* janela
  Personagem com avatar sobre pedestal e círculo mágico, compartimentos com borda da raridade, faixa dos 6 valores
  abaixo do avatar (o Dano é a faixa do combo, sem crítico), os 7 atributos e "Distribuir pontos" no estilo novo. No
  celular baixo a janela cabe inteira, mas fica pequena (compartimentos de ~24 px): resolver no polimento. Descartados: coluna de atributos à direita, duas janelas,
  mapa do andar inteiro.
- **Direção "Modern Dark Fantasy" (designer, 30/11/2026, sobre uma 2ª imagem de referência; atmosfera de RPGs de fantasia
  sombria, sem perder as proporções do Roblox):** painéis de metal negro com ornamentos, dourado vivo e brilhante nos
  destaques, molduras de relíquia antiga, círculos mágicos de runas com energia DOURADA, letra medieval legível.
  Decisões: **janela Personagem + mochila continuam juntas** (a referência separa o Inventário; o designer manteve uma
  só); **equipamento = ícones novos, um por peça** (metal, couro, pedra e gravuras douradas; peças 3D no corpo ficam
  fora por enquanto: o jogador aparece com o próprio avatar); **"materiais mais realistas" vale para personagens e
  itens** (NPCs, chefões, mobs, ícones, interface: refazer as TEXTURAS, mantendo malhas, ossos e animações); o cenário
  continua no Padrão de beleza (BONES). Ordem: A) pele nova da interface inteira; B) ícones das peças; C) telas que
  faltam (mochila com categorias, mapa e minimapa, loja, forja, conversas) já no estilo novo; D) texturas de NPCs,
  chefões e mobs. Cada etapa com aprovação antes da próxima.
  *Etapa A (30/11):* a pele feita no Blender foi substituída pelo **kit dourado do designer** (molduras e ícones em
  `lobby1-claude-code/hud/kit-hud-dourado` e `kit-icones-hud`), aplicado ao HUD e à janela Personagem sem mudar layout
  nem lógica: painel de metal dourado com gemas roxas sobre pedra, aba do título com estrela, losango do nível, barras,
  botões, compartimentos e ícones novos (um ícone por tipo de peça; brilho da raridade atrás do ícone). Aguardando
  aprovação. *Etapa C1 (30/11, aguardando aprovação):* Loja, Forja e conversas (fala e menu das Crônicas) no kit, sem
  mudar layout nem lógica; a Forja mostra o ícone do tipo de peça e o ícone da gema no lugar das siglas.
  *Troca de kit (05/12):* o designer não gostou dos assets dourados; comparou 6 folhas de molduras em prévias e
  escolheu **"Dark Metal Minimalist"** (metal escuro fino, pontos de brilho cobre, pedra escura no fundo das janelas).
  Aplicado no lugar do kit dourado no jogo inteiro, sem mudar layout nem lógica; os ícones continuam os do kit anterior.
  *Etapa C2 (30/11, aprovada):* abas da mochila **Todos, Armas, Equipamentos e Materiais** (gemas
  e Removedores). Só filtram a tela: a ordem, o espaço do baú (o contador continua x/50) e as regras não mudam. Em
  "Todos" a grade mostra os 50 espaços; numa categoria, só os itens dela e as linhas completadas.
- **Direção "Stylized Fantasy" (designer, 07/12/2026; substitui a "Modern Dark Fantasy" acima):** o documento oficial é a
  ART BIBLE em `lobby1-claude-code/art-direction/` (com a biblioteca de referências). Identidade Stylized Fantasy +
  Colorful Low Poly + Roblox; nada de dark fantasy, gótico ou metal realista. **Interface "Cartoon Fantasy RPG"**
  (referência: Fantasy RPG UI da dobo_ui), com as peças desenhadas por código: contorno escuro grosso, cor chapada com
  brilho em cima e beiço mais escuro embaixo, faixas de título com pontas dobradas. Ordem: 1) prévia do HUD e da janela
  Personagem; 2) aplicar no jogo; 3) ícones das peças (armas a partir do KayKit Fantasy Weapons Bits, CC0); depois
  lobby, NPCs e chefões, cada um com prévia. *Etapa 1 (07/12, aprovada):* entre as prévias roxa, pergaminho e três
  variações pastel, o designer escolheu **pergaminho com rosa, azul e menta**: janelas e quadros do HUD em pergaminho
  (marfim com estrelas), faixas de título em rosa pastel, círculos, fichas, abas e cartões em azul pastel, o que está
  selecionado (botão do menu, aba ativa) em verde-menta, texto escuro cor de tinta. Ficam: barras de Vida, Stamina e
  Mana em carmim, dourado e azul; cores das raridades (cinza, verde, azul, roxo, dourado). Letras: Luckiest Guy nos
  títulos (maiúsculas) e Fredoka One no resto, as duas nativas do Roblox. Prévias em `art-direction/previas/`.
  *Etapa 2 (07/12, aprovada):* kit aplicado no HUD, janela Personagem, Missões, Loja, Forja e conversas, sem mudar
  layout nem lógica; aba aberta em menta, as outras em azul. *Etapa 3 (07/12, aprovada):* os 31 ícones do atlas
  (barras, menu, missões, habilidades, poções, peças, gema, Removedor e atributos) modelados em 3D e renderizados em
  **low poly com sombra em 2 tons (cel shading facetado) e contorno escuro**, escolhido entre 3 acabamentos (suave,
  facetado sem contorno, facetado com contorno). A gema é branca facetada e o jogo tinge na cor do atributo. O
  compartimento vazio mostra uma **silhueta** da peça (tingir o ícone colorido virava borrão). *Etapa 4 (07/12,
  aprovada):* o resto da interface no mesmo kit, sem mudar layout nem lógica: janelas da Tábua dos Poceiros,
  do Quadro de Avisos (bilhetes em cartões de cores pastel) e da Parede dos Nomes em pergaminho com faixa rosa; tela de
  troca de andar e aviso do espectador; e o **texto no mundo** (nomes dos lugares, placas dos portais e balcões, nomes
  dos NPCs, o "!" da missão, números de dano, "+1 VIDA", placas do puzzle) em Luckiest Guy / Fredoka One com contorno
  grosso, no lugar da letra gótica (que a ART BIBLE não permite). Os nomes riscados na Parede dos Nomes usam a Fredoka.
  *Lobby (07/12, reprovado):* a prévia do Lobby 1 mais claro e colorido (luz, névoa e cores do Terrain e das rochas)
  não agradou: o lobby fica como estava. Daqui em diante, o passe da ART BIBLE vale **só para interface, assets e
  equipamentos** (08/12).
- **Interface anterior (layout provisório, inspirado na mochila do DDTank):** janela "Personagem" na tecla C com o
  personagem em 3D ao meio, o corpo à esquerda (Capacete, Armadura, Calças, Botas), arma e acessórios à direita
  (Arma, Pulseira, Colar), os atributos embaixo e a **mochila** (baú da conta) em grade ao lado. Clicar numa peça
  mostra os detalhes e a ação (Equipar/Trocar/Tirar). **Distribuir pontos** fica numa janela separada.

### Fortalecimento (+1 a +10)
- Cada nível dá **+10% dos atributos base da peça** (e do Poder, na arma): +10 = o dobro.
  - **Pontos quebrados ficam com decimais** (decisão do designer): Calças do Combatente (+1 FOR, +1 VIT) no +5 =
    +1,5 FOR, +1,5 VIT; Luvas Comuns no +1 = Poder +5,5%. Todo + aparece na tela (uma casa decimal).
  - Descartado: arredondar por peça (peças de 1 ponto não ganhariam nada de +1 a +4; o conjunto Combatente Comum
    no +3 daria FOR 9 / VIT 4 em vez de 9,1 / 5,2) e arredondar o total (alguns + não mudariam nada visível).
- **Custo em Gold:** `base da torre do item × 2^(nível − 1)`. Item da Torre 1: base 100 (+1 = 100, +2 = 200, +5 = 1.600,
  +10 = 51.200). Cada torre nova define a sua base, proporcional ao Gold que ela rende: o fortalecimento custa o
  mesmo esforço na torre de origem do item e acompanha a economia sozinho.
  - Descartado: ×5 por nível. A renda cresce por torre, o preço crescia 5× por nível: mesmo com 100× o Gold de hoje,
    um +10 pediria ~24 mil runs (+8 a +10 inalcançáveis na prática).
- **Chance de sucesso:** +1 a +3 = 100%; +4 = 90%; +5 = 80%; +6 = 70%; +7 = 60%; +8 = 50%; +9 = 40%; +10 = 30%.
- **Falha:** até +7 só perde o Gold. Falhar a tentativa de **+8, +9 ou +10 tira 1 nível** (ex.: +7 tentando +8 → +6;
  +9 tentando +10 → +8).
- **Itens de bênção** somam % à chance de sucesso. **Adiados (decisão do designer):** o fortalecimento saiu sem
  bênção; quanto ela soma e de onde vem se decide quando existirem as torres 2+ e a renda delas. Na Torre 1 o
  realista é chegar até +7, onde a bênção quase não muda nada (42 → 40 runs por peça).
  - Contas da análise (por peça, solo, ~450 Gold e 18 min por run; sem bênção: +8 = 122 runs, +10 = 1.379):

| Opção analisada | +8 | +10 | Bênçãos gastas até o +10 |
|---|---|---|---|
| Sem bênção | 122 runs | 1.379 runs (~414 h) | — |
| Drop do chefão, +10%, 1 por tentativa | 105 | 832 (−40%) | ~13 (qualquer chance > ~2% por chefão já sobra) |
| Drop do chefão, +10%, até 3 por tentativa | 83 | 438 (−68%) | ~19 |
| Loja, +10%, 1 por tentativa, 1.000 Gold | 108 | 861 | ~18 |

  - Ponto de atenção da loja: preço fixo vira troco nas torres que rendem mais Gold (aí todo mundo usa sempre).
- **Pedra de fortalecimento: adiada junto com a bênção** (decisão do designer). Os três papéis possíveis foram
  analisados (por peça, solo, mesmas hipóteses da bênção); nenhum muda o tempo até o +7, onde a Torre 1 chega:

| Papel analisado | +5 | +7 | +8 | +10 |
|---|---|---|---|---|
| Hoje (só Gold) | 8 runs | 42 | 122 | 1.379 |
| Obrigatória: 1 pedra + Gold por tentativa, 1 pedra por run | 8 | 42 | 122 | 1.379 |
| Obrigatória e rara (1 pedra a cada 4 runs) | 21 | 42 | 122 | 1.379 |
| Proteção: falhar do +8 ao +10 não tira nível (~8 pedras até o +10) | 8 | 42 | 99 | 620 |
| Chance: +10% por pedra, 1 por tentativa (= a bênção; ~21 pedras até o +10) | 7 | 36 | 97 | 819 |

  - **Obrigatória:** o Gold continua sendo o limite (uma peça até o +7 gasta ~8,5 tentativas; o conjunto, ~59). Só
    muda o tempo se for rara, e aí atrasa o começo. O ganho seria outro: um drop útil em toda run e não dar para
    fortalecer só com Gold (importa se o Gold um dia puder ser comprado ou trocado).
  - **Proteção e chance:** só fazem diferença do +8 em diante; decidir com a renda das torres 2+.
- **A Sorte NÃO afeta o fortalecimento** (exceção à regra da Sorte global): com itens da conta, todo mundo
  fortaleceria no personagem mais sortudo.
- **Ritmo de referência** (média com falhas, sem bênção, na torre de origem): +5 ≈ 8 runs, +7 ≈ 42 runs,
  +10 ≈ 1.400 runs, **por peça** (o conjunto de 7 peças no +7 ≈ 290 runs). O +10 é meta de longo prazo; os 3
  últimos níveis são ~97% do custo.
- **Venda da peça fortalecida** (decisões do designer; antes ela não era vendida): a loja paga o preço base (Comum
  10, Raro 50) **+ 1/3 da soma dos preços das tentativas** até o nível dela, na base da torre da peça. É o que gastou
  quem nunca falhou: a venda **nunca devolve mais do que o jogador gastou**, então fortalecer para vender sempre dá
  prejuízo. Sem item, direto na loja, com confirmação. O valor acompanha a base de cada torre sozinho.

| Nível | Soma na venda (Torre 1) | Runs | % do gasto médio |
|---|---|---|---|
| +1 | 33 | 0,1 | 33% |
| +3 | 233 | 0,5 | 33% |
| +5 | 1.033 | 2,3 | 29% |
| +7 | 4.233 | 9,4 | 22% |
| +8 | 8.500 | 19 | 15% |
| +10 | 34.100 | 76 | 5% |

  - Transferir continua melhor quando há outra peça para receber o nível (o +7 custa 6.400 e mantém tudo; vender
    devolve 4.233). A venda é para a peça que sobrou.
  - O preço da peça +0 (drops) continua Comum 10 / Raro 50: vendendo tudo, ~30 Gold por run (7% da renda).
  - Descartados: **item de recuperar** (drop que destrói a peça e devolve 1/3; a loja comprar direto faz o mesmo sem
    mais um item); **10 runs fixos** (uma peça +1 de 100 Gold devolveria ~4.500: o item viraria um drop de Gold);
    **1/3 do gasto médio** (+7 = 6.276, mas no +9/+10 14% a 20% dos jogadores receberiam mais do que gastaram);
    **1/2 das tentativas** (+7 = 6.350, quase o custo de transferir); **subir o +0** para 25/100 ou 50/200 (14% ou 29%
    da renda; fortalecer ficaria até ~20% mais rápido para todos).
  - *Implementado:* aba Vender da loja (a peça fortalecida aparece com o "+N" e o preço) e aviso de destruir.
- **Transferir o fortalecimento** (na Forja; decisões do designer):
  - As duas peças **trocam os níveis**: o Gibão Comum +7 com um Gibão Raro +0 vira Comum +0 e Raro +7. Nada se perde
    e serve também entre duas peças já fortalecidas. A gema de cada uma fica onde está.
  - **Custo: 1 tentativa do maior nível trocado**, na base da torre da peça que tem esse nível (Torre 1: +5 = 1.600
    Gold, 3,6 runs; +7 = 6.400, 14 runs, 34% de refazer; +10 = 51.200, 114 runs, 8% de refazer). Protege o investimento
    grande sem ser de graça.
  - **Só entre peças do mesmo tipo** (Arma com Arma, Armadura com Armadura...), mudando linha e raridade à vontade.
  - **Só para peça da mesma torre ou de uma mais baixa** (descer serve para passar a um personagem novo). Subir seria um
    atalho: um +7 feito numa peça da Torre 1 pago com o Gold da Torre 5 sai por 2,6 a 8 runs, contra 42 runs direto na
    peça da Torre 5 (Torre 10: 38× a 512× mais barato, nas hipóteses de renda ×1,5 e ×2 por torre).
  - Descartados: mover e zerar a origem (destino +0); perder 1 nível (recuperar custa 24 runs no +7 e ~990 no +10);
    20% do custo de refazer; grátis; qualquer tipo de peça; qualquer torre.
  - *Implementado:* aba **Transferir** da Forja: a peça escolhida à esquerda, à direita as peças compatíveis, como as
    duas ficam depois da troca e o custo; sempre pede um segundo clique.
- **Equipamento de torre mais baixa (decisões do designer):** a peça vai junto para qualquer torre e **vale inteira**
  (atributos, Poder, fortalecimento e gema). O que leva o jogador a trocar é a **Ressonância** (ver "Torre 2 e escolha
  de torre"): só as peças da torre em que ele está dão o bônus dela.
  - O fortalecimento continua sem subir de torre na transferência (só para a mesma torre ou uma mais baixa).
  - **Descartado: o Pergaminho de Ascensão** (item raro que levava o +7 para a peça da torre nova): a peça velha
    continuar valendo e a chave de acesso fazem esse papel (decisão do designer). Também descartados: custo de
    fortalecer igual em todas as torres (na Torre 5 o +7 sairia por 3 a 8 runs e o fortalecimento deixaria de segurar
    o Gold) e a peça velha valer **50%** numa torre acima (decisão do designer: atributos que caem na tela parecem
    punição).
- *Implementado:* janela da **Forja** (bigorna no lobby, tecla F / toque): à esquerda todas as peças da conta (as
  equipadas primeiro, marcadas com "E"); à direita a peça escolhida com o que dá agora e no próximo nível, a chance, o
  custo e o que acontece se falhar. As tentativas de +8 a +10 (as que podem tirar um nível) pedem um segundo clique.
  O "+N" aparece no canto da peça na Forja e no painel Personagem. O servidor sorteia e cobra; o Gold gasto e o novo
  nível são salvos poucos segundos depois da última tentativa.

### Gemas
- **1 gema por peça.** Níveis **1 a 5** = **1 a 5 pontos** no atributo da gema (gema nível 1 = 1 ponto).
- **Nível 1: só na loja**, **1.000 Gold** (todos os tipos custam o mesmo). Ajuda nas runs iniciais; nas torres
  intermediárias e avançadas (mais difíceis) quase não faz diferença, de propósito.
- **Nível 2 a 5: só drop do chefão** (a loja não vende), com **atributo sorteado** entre **6 tipos** (não existe gema
  de Sorte, combinando com "Sorte só nos acessórios").
- **Um sorteio de gema por chefão vencido**, por jogador (loot individual), além do item garantido. Cai **no máximo
  1 gema**; run perdida não sorteia. Avançado e Pesadelo existem nas **torres 6 a 10**.

| Torre | Normal | Avançado | Pesadelo (sempre cai gema) |
|---|---|---|---|
| 1 a 4 | — | — | — |
| 5 | Nv2 25% | — | — |
| 6 | Nv2 25% | Nv2 80% · Nv4 2% | Nv5 1% · Nv4 2% · Nv2 97% |
| 7 | Nv3 25% · Nv2 15% | Nv3 80% · Nv4 4% | Nv5 2% · Nv4 4% · Nv3 94% |
| 8 | Nv3 25% · Nv2 15% | Nv3 80% · Nv4 6% | Nv5 3% · Nv4 6% · Nv3 91% |
| 9 | Nv3 35% · Nv2 15% | Nv3 80% · Nv4 8% | Nv5 4% · Nv4 8% · Nv3 88% |
| 10 | Nv3 35% · Nv2 15% | Nv3 80% · Nv4 10% | Nv5 5% · Nv4 10% · Nv3 85% |

  - **Gema da torre:** Nv2 nas torres 5 e 6; Nv3 nas torres 7 a 10. O Normal das torres 7 a 10 também dá Nv2 (15%,
    no mesmo sorteio), que serve para a fusão 2→3 e para os outros personagens da conta.
  - **Avançado:** a gema da torre cai 80% das vezes, mais a chance de Nv4. **Pesadelo:** sempre cai gema; o Nv4 é o
    mesmo do Avançado, mais o Nv5, que vêm no lugar da gema da torre.
  - **Nv4 e Nv5 crescem com a torre:** Nv4 = 2% × (torre − 5); Nv5 = 1% × (torre − 5). Os 10% (Nv4) e 5% (Nv5) do
    designer valem na torre 10. Com chance fixa, a torre 6 (a mais fácil) seria o melhor lugar para caçar Nv5 (um
    grupo forte ganharia 2,25× mais Nv5 lá); com a rampa, as torres 6 e 7 nunca superam a 10, a 8 só com 67% de
    vitórias e a 9 com 50%.
  - **A Sorte do grupo multiplica as chances de gema** (regra dos achados raros: maior Sorte do grupo por perto),
    nunca passando de 100%.
- **Ritmo de referência** (solo; runs de 18 min; vitória em 90% no Normal, 70% no Avançado e 40% no Pesadelo;
  "atributo certo" = um dos 2 atributos que o personagem quer):

| Marco | Tempo (solo) | Com Sorte 50 no grupo |
|---|---|---|
| 1ª Nv2 | 1,3 h | 0,7 h |
| 7 Nv2 do atributo certo | 28 h (Normal), 11 h (Avançado) | 14 h (Normal) |
| 7 Nv3 do atributo certo | 25 h (torre 7 Normal), 19 h (torre 9 Normal), 11 h (Avançado) | — |
| 1ª Nv4 do atributo certo | 13 h (torre 10 Avançado) | — |
| 1ª Nv5 de qualquer atributo | 14 h (torre 10 Pesadelo) | — |
| 1ª Nv5 do atributo certo | 36 h | 18 h |
| 7 Nv5 do atributo certo | ~200 h | ~100 h |

  - Descartado: 10% no Normal (1ª Nv2 em 3,3 h, metade dos jogadores sem nenhuma após 7 runs, 7 Nv2 certas em 70 h).
- **Incrustar** (na Forja): ~**500 Gold** por gema.
- **Fundir** (na Forja): **3 gemas iguais** (mesmo nível e mesmo atributo) viram **1 do nível seguinte**, com o mesmo
  atributo. Uma gema encaixada precisa ser extraída antes.
  - Fusões que existem: **2→3** (200 Gold) e **4→5** (2.000 Gold). A 4→5 é o caminho lento para o Nv5 (~53 h para
    a 1ª do atributo certo só com o Avançado da torre 10).
  - **A gema da loja (Nv1) não funde** e **não existe a fusão 3→4.** Assim o Gold compra só o Nv1, o Nv4 só vem do
    chefão (Avançado/Pesadelo) e o Nv5 do Pesadelo ou de 3 Nv4 iguais.
  - Descartado: fundir tudo, inclusive gemas da loja. O Gold compraria qualquer nível: uma Nv5 sairia de 81 gemas da
    loja por ~89 mil Gold (~5 runs Normal da torre 10, na hipótese de renda mais baixa), contra ~36 h de Pesadelo
    pelo drop; exigir 5 gemas por fusão também não resolvia. Com a 3→4, o Normal da torre 10 faria Nv4 mais rápido
    (~11 h) que o drop do Avançado (~13 h).
- **Extração** (na Forja): gasta um **Removedor do mesmo nível da gema**, vendido **só na loja**:

| Removedor | Nv 1 | Nv 2 | Nv 3 | Nv 4 | Nv 5 |
|---|---|---|---|---|---|
| Gold | 100 | 200 | 400 | 800 | 2.000 |

- A gema extraída sai **inteira** e pode ir para qualquer equipamento do personagem ou da conta. **Intenção:** o
  jogador pensa a build antes de encaixar (errar custa Gold), mas tem liberdade total para colocar a gema onde achar
  melhor.
- **Onde ficam (decisão do designer): no baú de 50.** Gemas soltas e Removedores empilham por tipo (atributo + nível;
  Removedor por nível) e **cada pilha ocupa 1 espaço** do baú (máximo de 99 por pilha, trava técnica). Com o baú
  cheio, a loja não vende um tipo novo, a extração e a fusão que criariam uma pilha nova são recusadas; somar a uma
  pilha que já existe continua permitido. Aparecem na mochila do painel Personagem.
  - Descartados: bolsa à parte (sem limite de espaços) e bolsa com espaços próprios.
- **Peça com gema não é vendida** (decisão do designer), como a fortalecida: extraia antes (com Removedor).
  - Descartados: a gema voltar de graça na venda (todo mundo venderia a peça velha para tirar a gema sem Removedor,
    100 Gold no Nv1 e 2.000 no Nv5) e a gema sumir junto (perder uma gema cara num clique).
- **Removedores na loja hoje: só o Nv1** (decisão do designer). Os Nv2 a Nv5 entram junto com as gemas Nv2+ (torres
  5+); antes disso o jogador gastaria Gold num item sem uso.
- **Sobras (decisão do designer):** gemas e Removedores são vendidos na loja **a 10%**: gema = **100 Gold por nível**
  (Nv1 = 100, Nv5 = 500), Removedor = 10% do preço (Nv1 = 10, Nv5 = 200). Um por clique; gema Nv2+ pede confirmação
  (vale mais do que a venda paga). Vender rende sempre bem menos que comprar: não vira fonte de Gold. Também dá para
  destruir a pilha inteira (arrastar para fora da mochila).
  - Descartados: 5% (Nv1 = 50) e 10 Gold fixo (uma Nv5 valeria o mesmo que uma Nv1).
- **Gema do chefão com o baú cheio** (torres 5+; decisão do designer): **vira Gold** pelo preço de venda, com o aviso
  de baú cheio, igual à peça de equipamento.
  - Descartados: ficar guardada esperando espaço (mais um lugar para as coisas se acumularem) e se perder (uma Nv5
    perdida são ~36 h de Pesadelo).
- *Implementado:* incrustar custa **500 Gold** (qualquer nível); para trocar a gema de uma peça, extraia antes. O
  fortalecimento **não** multiplica a gema (cada + dá 10% dos atributos **base** da peça). Como o equipamento, a gema
  soma por fora dos pontos distribuídos e vale 1,5× num atributo de scaling da classe.

### Forja (no lobby)
- **Funções do início:** **incrustar gemas** (~500 Gold), **fundir gemas**, **fortalecimento** e **extração de
  gemas** (com Removedor).
- *Implementado:* bigorna atrás da loja (mesmo lado), com as abas **Fortalecer**, **Transferir** (trocar o
  fortalecimento de duas peças), **Gemas** (incrustar uma gema do baú na peça escolhida, ou extrair a que está nela) e
  **Fundir** (as gemas do baú; 3 iguais viram 1 do nível seguinte). A gema encaixada aparece como um quadradinho da cor do atributo, com o nível, no canto da peça. Fica
  longe o bastante da loja para as duas janelas não abrirem juntas.
- *Futuro:* fabricação (receitas e fragmentos) e **encantamento** (boost de atributo no equipamento).

### A definir
- Como se obtém o Berserker; em que torres caem as armas intermediárias e avançadas (fora o Soco Inglês do
  protótipo).
- Itens de bênção e pedra de fortalecimento: se entram, quanto somam e como se obtêm (adiados; análise em
  "Fortalecimento").
- Épico e Lendário (com os modos Avançado/Pesadelo): chance de cada raridade por modo e por torre, preço de venda
  (hoje Comum 10, Raro 50), cores (sugestão: roxo e laranja) e o que a fabricação faz.
- Gemas, para quando as torres 5 a 10 forem construídas:
  - um **teto para a Sorte** nos achados (hoje um único personagem com muita Sorte multiplica os drops do grupo
    inteiro; ex.: Sorte 300 = chances ×7);
  - nível mínimo para usar cada gema;
  - quem entra no meio da run sorteia gema do chefão? (o item garantido já segue a regra: só quem entrou antes do
    andar do chefe);
  - a renda de Gold das torres 2 a 10 e os multiplicadores dos modos (as contas usaram hipóteses).
- O custo de incrustar é o mesmo (500 Gold) em todo nível de gema; rever quando existirem as gemas Nv2+ e a renda das
  torres 5+.

### Ordem de construção
1. ~~Baú da conta, 7 slots, equipar e drop do boss (atributos somando).~~ **Feito** (mais o drop dos mobs, a venda
   na loja e o painel Personagem).
2. ~~Forja no lobby + fortalecimento.~~ **Feito** (sem itens de bênção, adiados).
3. ~~Gemas: nível 1 e removedores na loja; incrustar, fundir e extrair na Forja.~~ **Feito** (a fusão só tem gemas
   para fundir quando existirem as torres 5+; até lá, testar com o DevService: "GiveGems").
4. ~~Com a Torre 2: o catálogo da Torre 2 e a Ressonância.~~ **Feito** (ver "Torre 2 e escolha de torre").
5. Depois: fabricação (depende dos modos Avançado e Pesadelo), raridades Épico e Lendário (junto com esses modos) e
   encantamento.

## Torre 2 e escolha de torre (decidido pelo designer; em construção)

### Runs e portais
- **Várias runs no mesmo servidor:** cada grupo (1 a 4) tem a sua run, montada num ponto separado do mapa; o lobby
  continua com todo mundo junto.
  - Descartados: servidor separado por grupo (teleporte; dois places, não testa no Studio) e 1 run por servidor de 4
    (desconhecidos virariam um grupo forçado).
- **Um portal por torre, com espera:** pisar no portal abre uma espera de ~10 s; quem pisar no mesmo portal nesse tempo
  entra no grupo (até 4) e a run começa. O portal de uma torre trancada mostra o que falta.
  - Descartados: grupo antes e torre depois (mais telas) e portal único com menu.
- **Entrar no meio: só amigos.** Um amigo de quem está na run entra nela pelo portal da torre (vai para o andar atual;
  as regras do chefão continuam: quem chega no andar dele não ganha o prêmio). Desconhecidos criam a própria run.
- **Servidor de 16 jogadores** (até 4 grupos cheios, ~120 mobs no pior caso). AÇÃO MANUAL no Creator Hub.

### Acesso às torres
- **Nível mínimo + acesso:** a Torre 2 exige o **nível 10** e o **acesso**, que é **vitalício e da conta** (todos os
  personagens da conta; cada um ainda precisa do nível). No portal, **cada um do grupo** precisa ter os dois.
- **O acesso vem só da missão** (decisão do designer): a **Chave de Cristal** nunca cai do chefão; quem a forja é a
  Ariadne, no fim da missão "O Caminho de Cristal" (ver "Missão e história"). Todo jogador leva ~4,5 runs (~1,1 h;
  até 13/12, com as etapas em ordem, eram ~15 runs).
  - Antes era chave OU missão: a chave caía do chefão da torre anterior com 5% por jogador (em média 20 vitórias; 10%
    dos jogadores passariam de 45). Somando os dois caminhos, o acesso vinha em média com ~10,7 vitórias; só pela
    missão é ~15 para todos (+40% na média, sem sorte). Descartados: só a chave (azar sem saída) e chave OU missão.
- *Implementado:* portal da Torre 2 no lobby (à direita, atrás do da Torre 1). Quem pisa sem os requisitos vê
  "TORRE 2 TRANCADA" e o que falta; a torre liberada mostra o aviso "TORRE 2 LIBERADA!". O acesso fica no save da conta
  (v7). Os avisos que chegam juntos (nível, torre concluída, item, torre liberada) se empilham sem se cobrir.
  A chave de 5% do chefão saiu: o portal trancado diz "Precisa da Chave de Cristal (missão O Caminho de Cristal)".

### Números da Torre 2
- **Teto de nível: 20** (+10 por torre). Do 10 ao 20 são 40.648 XP: ~8,5 runs (2,6 h).
  - A curva de XP (cada nível 35% mais caro) **precisa mudar antes da Torre 3**: o nível 30 custaria 223 mil XP só ele.
  - Descartados: teto 15 (chega na primeira vitória) e 30 (~180 runs com a curva atual).
- **Recompensa ×2** (XP e Gold por run): ~4.760 XP e ~900 Gold solo; chefão 3.000 XP e 600 Gold. **Base da Forja da
  Torre 2 = 200** (o +7 continua em ~42 runs). Descartados: ×1,5 e ×3.
- **Mobs e chefão ×2,25** (vida e dano; com a Ressonância abaixo). A rampa de +15% por andar continua dentro da torre.
  - Antes era ×1,75 (o andar 1 com a força do andar 5 da Torre 1), pensado junto com a peça velha a 50%, que saiu.
- **Equipamento ×2:** as mesmas linhas, com o dobro dos pontos e do Poder da Torre 1 (o Comum da Torre 2 = o Raro da
  Torre 1; segue a referência "conjunto Comum ≈ metade dos pontos do nível máximo da torre"). Nível mínimo 10.
  Descartados: ×1,5 e ×3.
- **Ressonância (decisão do designer):** os atributos nunca caem. Numa run da Torre 2 em diante, **cada peça equipada
  da torre em que se está (ou de uma acima) dá +7% de dano e -3,5% de dano recebido**; o conjunto completo (7 peças)
  dá **+50% / -25%**. A peça de torre mais baixa vale inteira, só não ressoa. A Torre 1 fica como foi validada (sem
  Ressonância). Na tela: "Ressonância 3/7: +21% dano, -11% dano recebido", acima da barra de ações.
  - Índice de dificuldade (média do tempo para matar e do tempo para morrer, em relação ao poder do jogador; **1,75 =
    o chefão da Torre 1 vencido solo no nível 10 sem equipamento, validado como "desafiador"**):

| Lutador, chefão da Torre 2 | Índice |
|---|---|
| Nível 10, equipamento da Torre 1 (Comum / Raro / Raro +7), sem Ressonância | 3,20 / 2,68 / 2,15 (não passa) |
| Andar 1 com o mesmo equipamento | 1,83 / 1,53 / 1,23 (dá para jogar) |
| Nível 15, conjunto Comum da Torre 2, Ressonância 7/7 | 1,62 (passa) |
| Nível 20, conjunto Raro da Torre 2, Ressonância 7/7 | 1,09 |
| Nível 20, ainda com o Raro +7 da Torre 1 | 1,65 (passa com esforço) |

  - Descartados: a peça velha valer 50% (atributos caindo na tela); só números, com equipamento ×3 e mobs ×2,25 (o
    conjunto Comum da Torre 2 no nível 15 ficaria em 1,99, e os números crescem rápido: na Torre 10 o equipamento
    valeria 19.683× o da Torre 1); a arena do chefão só abrir com 4+ peças da torre (uma trava: ~8 runs juntando
    peças dos mobs).
- **Armas da Torre 2 (decisão do designer):** as duas do Lutador, Luvas e Soco Inglês, em versão Torre 2.
- **Venda das peças da Torre 2 (decisão do designer):** o dobro, Comum 20 / Raro 100 (acompanha a renda; também vale
  quando o drop vira Gold com o baú cheio). O que o fortalecimento soma dobra sozinho com a base da Forja (200).
  Descartado: o mesmo 10 / 50 (vender drops valeria metade em proporção).
- *Implementado:* teto 20, mobs e chefão ×2,25, XP e Gold ×2, catálogo da Torre 2 (14 peças, com a marca "de
  Cristal"), drops da Torre 2 só com peças dela, Forja (+1 = 200), venda (20 / 100) e a Ressonância. Medido: Brutamontes do andar 2 com 155 de vida; chefão com 2.700 de vida, 3.000 XP e 600 Gold; com 3
  peças da Torre 2, dano +21% (192 → 233 num golpe base 100) e dano recebido -11% (91 → 81), atributos iguais aos do
  lobby; na Torre 1, Ressonância 0.

### Conteúdo da Torre 2
- **Arremessador** (mob novo, à distância): marca um círculo (raio 4) onde o jogador está e a pedra cai 0,8 s depois.
  Base na escala da Torre 1: vida 40, 10 de dano, alcance 30 (na Torre 2, ×2,25). **1 a cada 3 mobs** (~1 por sala de
  combate); os Brutamontes seguram o jogador. Descartados: projétil voando; metade dos mobs; 1 a cada 5.
  - **De perto: fica parado arremessando** (decisão do designer); só anda para chegar ao alcance ou à linha de visão
    (não arremessa em quem não vê). Descartados: recuar para manter distância (vira perseguição no labirinto); soco
    fraco de perto.
  - **Ritmo: 1 pedra a cada 2,3 s** (aviso 0,8 + recarga 1,5, a do Brutamontes): 4,3 de dano/s se ninguém desviar
    (Brutamontes 5,7). Descartados: a cada 3,0 s (3,3/s) e a cada 1,8 s (5,6/s, viraria o perigo principal).
  - **Recompensa igual à do Brutamontes** (8 XP, 1 a 3 Gold na escala da Torre 1): a run da Torre 2 continua com ~4.760
    XP. Descartado: proporcional à vida (5 XP: -4,6% de XP por run, 9,0 runs do nível 10 ao 20 em vez de 8,5).
  - **Proporção fixa por andar** (decisão do designer): 1/3 dos mobs do andar, no máximo 1 por sala e nunca numa sala
    sem Brutamontes (andares 3-4: exatamente 1 por sala). Descartado: sorteio de 1/3 por mob (11% das salas de 2 mobs
    sem Brutamontes; 30% das salas de 3 sem Arremessador).
  - A pedra já lançada cai mesmo se o Arremessador morrer durante o aviso (círculo no chão = perigo, sempre); o golpe
    do Brutamontes continua cancelando se ele morrer.
  - *Implementado:* medido no lobby, a 20 studs: aviso no ponto exato do jogador, pedra caindo aos 0,5 s, dano aos 0,8
    s (9 = 10 menos a Defesa), um aviso a cada ~2,35 s; sair do círculo = 0 de dano; matar no aviso = a pedra cai;
    a 5 studs fica parado e arremessa; 8 XP e 1-3 Gold. Numa run da Torre 2: andar 1 com 5 Arremessadores em 16 mobs,
    andar 3 com 1 por sala, andar 5 com 9 em 30; nenhuma sala sem Brutamontes; vida no andar 5 = 144; pedra de 27 no
    andar 3.
- **Chefão: Geomante das Rochas** (mago de pedra; +50% de vida por jogador extra). Os números abaixo eram os da Torre 2
  com ×1,75 (vida 2.100); com ×2,25 a base fica na escala da Torre 1 (vida 1.200; danos 23 / 22 / 26) e o jogo
  multiplica: vida 2.700, danos ~51 / 49 / 58, a mesma proporção em relação ao Guardião.
  - **Chuva de Rochas** (tipo novo: mira em cada jogador): círculo de raio 6 embaixo de cada um, aviso de 1,2 s, 40 de
    dano (com ×1,75), 3 ondas seguidas.
  - **Onda Sísmica:** círculo de raio 12 em volta dele, aviso de 1,2 s, 38 de dano (com ×1,75; pune quem cola).
  - **Rajada de Pedra:** faixa à frente de 24 × 6, aviso de 1,0 s, 45 de dano (com ×1,75).
  - Descartados: Carcereiro Acorrentado (anel que acerta quem está longe) e Touro de Bronze (investida pela arena).
  - **As 3 ondas da Chuva são em sequência:** aviso de 1,2 s, impacto, e a onda seguinte mira de novo onde cada jogador
    está (quem anda escapa de todas; parado, leva as 3). Como vencer: andar sem parar e bater nas pausas.
  - **Ritmo: a mesma pressão do Guardião** (decisão do designer): pausa parado depois de cada ataque, Chuva 2,0 s,
    Onda 1,4 s, Rajada 1,3 s, e 1,0 s de recarga. 8,7 de dano/s base se acertar tudo (igual ao Guardião), parado 35%
    do tempo; o índice da tabela acima (1,62 com o conjunto Comum da Torre 2 no nível 15) continua valendo.
    Descartados: as pausas do Guardião (0,8 a 1,0 s: +16% de pressão, índice 1,75) e mais calmo (-9%, índice 1,55).
  - **Chuva a qualquer distância** (decisão do designer): sorteada entre os ataques que alcançam o alvo (de longe é a
    única; de perto, 1 em 3). A Onda sai com alguém a até 9 studs; a Rajada, até 20. Descartado: Chuva só com o alvo a
    12+ studs (o Lutador solo quase não a veria).
  - Corpo: 7 × 11 × 7, cor de terra, Defesa 10 e velocidade 8 (o Guardião anda a 9). Recompensa igual à do Guardião
    na escala da Torre 1 (1.500 XP e 300 Gold; a Torre 2 dobra).
  - *Implementado:* medido no andar 5 da Torre 2: 2.700 de vida; Onda 45, Chuva 47 por onda e Rajada 53 de dano no
    personagem de teste (os números base × 2,25, menos a Defesa); as 3 ondas a cada 1,2 s, cada uma embaixo do
    jogador mesmo depois de ele andar 10 studs; desviando das ondas, 0 de dano; depois da Chuva, o próximo ataque 3,0 s
    depois (pausa + recarga); Rajada 6 × 24 apontada para o jogador. Derrotado: 3.000 XP, 600 Gold, peça da Torre 2
    ("Couraça do Guardião de Cristal") e volta ao lobby.
- A definir: o conteúdo da missão.

### Cripta das Almas Esquecidas (andares da Torre 2; decisões do designer, 14/12)
- **Documento do designer:** `lobby1-claude-code/Torre 2/TORRE 2 — CRIPTA DAS ALMAS ESQUECIDAS.md` (+ 13 imagens em
  `Designer Rerencia/`). A Torre 2 vira uma **cidade funerária abandonada** em 3 camadas: superfície (ruínas, casas,
  torres de vigia, cemitérios, mausoléus, praças; os escombros e a arquitetura formam o labirinto), subterrâneo
  (catacumbas que ligam partes do mapa, achadas explorando) e áreas secretas (paredes falsas, portas em mausoléus,
  estátuas com mecanismo, o domínio do Boss Secreto). Construção em 7 etapas, cada uma aprovada antes da seguinte.
  **Substitui o cenário da "ruína metalizada"** do Guia de Designer (seção 7); os modelos de lá continuam (abaixo).
- **Andares = quarteirões prontos sorteados:** quarteirões montados à mão (praça, cemitério, mausoléu, casas em
  ruína, torre de vigia...), com variações; a cada andar o gerador escolhe, gira e liga numa grade, pela semente (o
  wipe refaz igual). Descartados: tudo por código como a Torre 1 (a cidade perde composição) e mapas fixos (depois da
  1ª run todos saberiam onde ficam os segredos).
- **Céu de verdade:** céu noturno estrelado com nebulosas e lua (skybox, sem custo de geometria no celular), luz
  ambiente azulada e fontes quentes (tochas, lanternas, brasas). Explicação proposta: a Dobra mostra o céu que a
  cidade via (gancho do capítulo 2, "O Segredo do Sol"). Descartada: abóbada de caverna com cristais imitando
  estrelas (mais pesada, convence menos).
- **Boss Secreto = Kokuryū** (confirma a decisão de 28/11): a cidade foi erguida sobre o túmulo dele, e o santuário
  funerário escondido é a cripta onde ele dorme. Descartado: um Lich novo (modelo e golpes do zero).
- **Inimigos: ficam os modelos de 27/11.** O esqueleto de metal é o Esqueleto Guerreiro (no lugar do Brutamontes, com
  os mesmos números), o Arremessador vira um Esqueleto Arqueiro (a mesma mecânica do círculo, com flechas) e o
  cavaleiro de espinhos é o chefão do andar 5. Liches, zumbis e espíritos entram depois, um de cada vez. Descartados:
  decidir os inimigos só na etapa 5 e refazer todos no tema novo.
- **Estilo:** valem as referências low poly estilizadas do documento (ART BIBLE); as realistas servem só para
  composição e clima. Nada de terror realista.
- **Ainda a decidir:** a marca "de Cristal" (peças e chave) no tema da necrópole; a chance de 5% da sala secreta
  contra o acesso "só por exploração" do documento; o que o Baú/Tábua dos segredos vira na Torre 2.

### Ordem de construção da fase
1. ~~Runs separadas (várias por servidor), portal com espera, amigos no meio.~~ **Feito.**
2. ~~Portal da Torre 2, acesso (nível + chave), save novo com as torres liberadas da conta.~~ **Feito** (a run da
   Torre 2 ainda usa o conteúdo da Torre 1 até a etapa 3).
3. ~~Torre 2: teto 20, recompensa, mobs, catálogo e Forja da Torre 2, Ressonância.~~ **Feito** (nomes: ver "Mundo e temas").
4. ~~Arremessador.~~ **Feito.**
5. ~~Geomante das Rochas.~~ **Feito.**
6. ~~Missão de acesso e o Observador (ver "Missão e história").~~ **Feito.**

## Missão e história (decidido pelo designer; etapas 1 a 3 construídas)

### O Observador (a história do jogo)
- A história inteira está em [As Crônicas do Observador](<Ascending Labyrinths — Lore As Crônicas do Observador.md>):
  a civilização de Áuren, a Mana, o cientista Nexos, o Ressonador e a Ruptura que criou os labirintos. **10 capítulos,
  1 por torre concluída** (Torre 1 = Capítulo 1 "A Cidade de Luz", Torre 2 = Capítulo 2 "O Segredo do Sol"...).
- **O Observador** (decisão do designer: sem nome, só o título) fica no lobby: manto longo, capuz com o rosto na
  sombra, olhos com o brilho ciano da Mana, partículas flutuando. Quando há capítulo novo, mostra um "!"; com nada
  novo, abre um menu para rever os capítulos já liberados. Na 1ª vez o capítulo não pula; depois, botão "Pular".
- **Construção em fases** (decisão do designer): agora a conversa (caixa de texto com efeito de máquina de escrever,
  ~90 letras por fala, toque para avançar, câmera fechando no rosto dele); as cutscenes com os cenários de Áuren
  (câmera, palcos fora do mapa, efeitos) entram depois, por cima do mesmo sistema.
- **Ressonador x Ressonância** (decisão do designer): os dois nomes ficam, como eco proposital: as peças de cada torre
  "ressoam" com a Mana daquele pedaço de Áuren, como o Ressonador fazia com as cordas. Descartado: renomear um deles.
- Descartados: os nomes Nyx e Vael; a história curta proposta antes (substituída pelas Crônicas); conversa opcional.

### Missão: O Caminho de Cristal (acesso à Torre 2)
- **Uma lista em vez de etapas em ordem** (decisão do designer, 13/12), com **3 vitórias e 150 mobs**: **~4,5 runs
  (~1,1 a 1,4 h)**, começando depois da **1ª vitória na Torre 1**. Ariadne entrega a lista inteira de uma vez e os itens contam todos ao
  mesmo tempo, em qualquer ordem: cada vitória conta para vários itens. Ensina sistemas (Forja, venda) e conta a
  história.
  - Antes (até 13/12): 9 capítulos com NPCs, em ordem, ~14,5 runs (~3,5 a 4,4 h). Era o gargalo da Torre 2: o nível
    10 chega em ~4 runs.
  - Simulado (todas as runs vencidas, ~110 mobs por run, 40% de chance de vencer sem perder vida):

    | Opção | Runs (média) | 90% dos jogadores em até |
    |---|---|---|
    | Antes: em ordem, números cheios | 14,5 | 17 |
    | Em ordem, metade dos números | 9,5 | 12 |
    | **Lista, 3 vitórias e 150 mobs (escolhida)** | **4,5** | **6** |
    | Lista, 5 vitórias e 250 mobs | 6,2 | 6 |
    | Lista, 6 vitórias e 300 mobs ("metade do tempo": 1ª escolha, reduzida no mesmo dia) | 7,1 | 7 |

  - Com 3 vitórias, a missão anda junto com o nível 10 (~4 runs). O item que mais segura é "vencer sem perder vida":
    ~1 em 5 jogadores ainda falta só ele depois das 3 vitórias.
  - Descartados: só juntar 15 fragmentos (quase sem eventos); em ordem com metade dos números; a lista com 6 vitórias e
    300 mobs (escolhida primeiro; o designer reduziu) e o meio-termo de 5 vitórias. (Antes, "etapas abertas em paralelo" tinha sido descartada
    por pedir números maiores; com a lista, os números ficaram MENORES que os antigos, porque as vitórias contam em
    vários itens de uma vez.)
- **NPCs no lobby** (decisão do designer): o Observador, **Ariadne** (a Guia; grega, deu a Teseu o fio para sair do
  Labirinto), **Brokk** (o Ferreiro, na Forja; o anão nórdico que forjou o martelo de Thor) e **Tanu** (o Mercador, na
  loja; um tanuki, bicho da sorte nos negócios do folclore japonês). Descartados: só o Guia; Guia + Ferreiro.

| # | NPC | Objetivo | Tamanho |
|---|---|---|---|
| 1 | Observador | ouvir o Capítulo 1, "A Cidade de Luz" | história |
| 2 | Ariadne | conversar: a Torre 2 está selada por cristal de Áuren; só a Chave de Cristal abre; ela entrega a lista | — |
| 3 | **a lista** | os 5 itens abaixo, todos ao mesmo tempo, em qualquer ordem | ~4,5 runs |
| | — | Fragmentos do Fornax: 1 por vitória na Torre 1 (as vitórias e os Fragmentos de antes viraram um item só) | 3 vitórias |
| | — | derrotar 150 mobs na Torre 1 | ~2 runs |
| | — | vencer a Torre 1 sem o grupo perder vida | ~2-3 vitórias |
| | Tanu | vender 2 peças na loja (só conta depois de falar com ele) | o Gold ajuda na Forja |
| | Brokk | fortalecer uma peça até +3 (só conta depois de falar com ele; uma peça +3 que já existe vale) | 700 Gold |
| 4 | Ariadne | conversar: ela forja a Chave de Cristal; Torre 2 liberada para a conta | acesso vitalício |

- **Regras:** o progresso é da **conta** (vale para todos os personagens, como o acesso). Em grupo, cada um avança por
  si: a vitória conta para quem estava na run antes do andar do chefão (a regra do item); o mob conta para quem recebe
  o XP dele. O HUD mostra uma linha por item que falta (ex.: "Fragmentos do Fornax (2/3)", "Fale com Tanu, na
  loja"); o NPC com algo a dizer (inclusive quem libera um item da lista) ganha um "!" em cima.
- **Falar libera o item** (decisão do designer, 13/12): a venda e a Forja só começam a contar depois da conversa com o
  Tanu e com o Brokk (a conversa ensina o sistema). Os outros três itens já contam desde a conversa com a Ariadne.
- Save v12: o contador de cada item fica no progresso da missão. Quem estava no meio das 14 etapas antigas foi para a
  lista com crédito do que já tinha feito (etapa antiga cumprida = item cheio; as 4 vitórias e os Fragmentos somam no
  item, até o alvo). Contador salvo acima do alvo (o alvo diminuiu no Balance) desce para o alvo ao carregar.
- Falas: as do Observador vêm das Crônicas; as de Ariadne, Brokk e Tanu foram aprovadas pelo designer (no código).
  13/12 (aprovadas pelo designer): a fala de entrada da Ariadne entrega a lista inteira ("Guarde esta lista", "Traga
  três", "Derrote 150 delas", "vença a torre uma vez sem que o seu grupo perca vida", "Fale com Tanu, na loja, e com
  Brokk, na Forja", "Faça na ordem que quiser"); o Brokk abre com "Hmpf. Ariadne mandou você." (não cita mais o Tanu:
  dá para falar com ele primeiro); a chave pede "Três fragmentos"; enquanto a lista não acaba, a Ariadne diz "Ainda
  falta coisa na lista. Eu espero aqui."; saíram as 3 conversas do meio da Ariadne (mobs, sem perder vida,
  fragmentos), porque a lista vem de uma vez.
- *Implementado:* os 4 NPCs no lobby (greybox; "Falar" com F), a caixa de conversa (máquina de escrever, câmera no
  rosto do NPC, o próprio personagem some só na tela dele, prompts e chat escondidos), o menu das Crônicas, o quadro da
  missão no canto direito (pisca quando a etapa muda) e o "!" em cima de quem tem algo novo. O aviso "TORRE 2
  LIBERADA!" espera a última conversa fechar. A lista (13/12) foi testada no Studio do começo ao fim: a vitória sem
  perder vida conta nos Fragmentos e no "sem perder vida" juntos; cada conversa (Tanu, Brokk) libera o seu item uma vez
  só e apaga o "!"; vendas e Forja +2/+3 contam; a última vitória fecha a lista e vai para a Ariadne; a chave libera a
  Torre 2; falar com o Brokk com uma peça +3 no baú, quando só faltava ele, fecha a lista na hora. A janela Missões
  mostra os itens recuados, os cumpridos apagados.
  Teste das etapas em ordem (antes da lista): capítulo 1 na 1ª vitória; as 4 vitórias contam uma a uma; mob de uma
  run real da Torre 1 conta (199 → 200); 2 vendas; Forja +2 mostra "+2/+3" e o +3 conclui; vitória com wipe e vitória na Torre 2 não contam no "sem perder vida"; 5 vitórias dão os 5 fragmentos;
  a conversa final libera a Torre 2 (save `"towers":[2]`). A fala mais longa das Crônicas (99 letras) cabe na caixa
  em 2 linhas.
  Falta: as cutscenes das Crônicas e modelos de verdade para os NPCs.

### Ordem de construção
1. ~~Save novo (v8): capítulos liberados e vistos, progresso da missão.~~ **Feito.**
2. ~~NPCs no lobby, caixa de conversa, capítulos do Observador e menu para rever.~~ **Feito.**
3. ~~A missão (etapas, contadores, HUD, "!") e a chave só pela missão.~~ **Feito.**
4. Depois: as cutscenes das Crônicas.

## Dificuldades (futuro)

- Modos **Normal**, **Avançado** e **Pesadelo**. Avançado e Pesadelo existem só nas **últimas 5 torres: 6 a 10**
  (decisão do designer). O que cada modo dá em gemas: "Equipamentos > Gemas".
- Quanto mais difícil: **muito mais Gold e drops melhores**; o **XP aumenta só um pouco** (nada discrepante, para a
  progressão continuar lenta e constante). O objetivo é ser difícil de verdade, não um atalho de XP.
- A definir: o que muda em cada modo (vida/dano dos mobs, nº de mobs, vidas do grupo, ataques extras do boss...),
  multiplicadores de recompensa e se os modos exigem nível mínimo ou concluir o modo anterior.

## Status do protótipo

- **Protótipo concluído e validado pelo designer** (M1 a M7, boss e vidas): o loop de subir andares, enfrentar mobs
  e o chefe no final, com vidas, Gold, XP, atributos e evolução linear lenta, é constante e **não frustrante**.
  Jogar solo é desafiador (bom). Nenhum bug de programação encontrado na run completa.
- Próximos passos (registrados ao longo deste resumo): lobby e escolha de torres, escolha manual de pontos de
  atributo, salvar o progresso (DataStore), dificuldades, mais classes/armas/árvore de skills, drops e itens,
  puzzle mais longo (30 a 90 s), vida comprada com limite.

## Regra técnica

- O servidor tem autoridade sobre tudo: dano, XP, Gold e drops.
