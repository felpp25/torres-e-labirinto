---
name: vfx-habilidades
description: Fazer ou refazer efeitos visuais (VFX) de habilidades e golpes no Ascending Labyrinths: malhas de efeito entalhadas por ruído no Blender (a técnica dos 6 tutoriais de VFX de anime que o designer escolheu: esfera de energia, corte, tornado, raio, partículas, bola de fogo), camadas em tons com uma escura de contraste, partículas em flipbook e fumaça preta, Beams, impacto (impact frame, tremor, FOV) e a biblioteca src/client/Vfx.luau. Use ao criar o efeito de uma habilidade nova, ao mudar o de uma existente (Guerreiro, Mago, Arqueiro, Lutador, chefões), ao assistir a um vídeo de referência de VFX e ao gravar o vídeo de aprovação de efeitos.
---

# Efeitos de habilidade (VFX)

Efeito de habilidade neste jogo = **camadas de malha de efeito ENTALHADA + partículas + Beams + "sensação"** (flash,
tremor, impact frame, FOV), tudo no CLIENTE e só visual. O servidor decide o golpe e avisa; o efeito nunca decide
dano (regra c do CLAUDE.md).

Feito em 13/12 a pedido do designer ("efeitos mais atuais, mais bem feitos"), a partir dos 6 tutoriais de VFX de anime
do canal BlenderBuilder que ele baixou em `Referencias de VFX/` (na raiz; fora do git). Assistidos de verdade: quadros
com OpenCV (`scripts/folha-video.py`) e a fala transcrita offline (faster-whisper). Para assistir a um vídeo novo:
folha de quadros a cada ~6 s, depois quadros nos trechos que importam, e a transcrição (ver "Assistir a um vídeo").

## Onde fica cada coisa

| Peça | Arquivo / asset |
|---|---|
| Biblioteca (cliente) | `src/client/Vfx.luau`: malhas, anéis, pilares, tornado, raio, partículas, flash, tremor, impact frame |
| Efeitos das classes | `src/client/Controllers/ClassFxController.luau` (marcadores das animações + Remote `SkillFx` + auras/escudo por Attribute) |
| Efeitos do Lutador | `src/client/Controllers/FighterFxController.luau` (marcadores "Impacto"/"Carga" dos golpes; tabela `STRENGTHS` por força: leve, rajada, pesado, final) |
| Kit comum | `src/client/Controllers/AttackFxController.luau` = só o `kit` (pasta, `animate`, `towards`, `fovKick`, `screenLines`, `hitstop`). O `Vfx` requer o AttackFxController: por isso os efeitos do Lutador ficam num controller à parte |
| Texturas (gera PNG) | `scripts/vfx-texturas.py` (numpy + PIL) → `lobby1-claude-code/modelos/animacoes/Vfx*.png`, `P*.png` |
| Malhas ENTALHADAS (a técnica dos tutoriais) | `scripts/blender/vfx_anime.py` → `.../equipamentos/VfxAnime.glb` + `VfxAnime.json`; asset `87819124324262`; no cache como `Anime_<nome>` (Neon, sem textura) |
| Malhas texturizadas (v2: asas, arco, flecha, domo, sino, espiral, placa, pedra, espinho, elo) | `scripts/blender/vfx.py` → `.../equipamentos/Vfx.glb` + `Vfx.json`; asset `71145320118353` |
| Cache no place | `scripts/classes-vfx-modelos.luau` (rodar no Edit; tabelas `MESHES` e `ANIME`) → `ReplicatedStorage.ClasseFxModelos.Vfx` |
| Folha de quadros | `scripts/folha-video.py` (OpenCV) |

As duas malhas sobem como nova versão do MESMO asset (PATCH `/assets/v1/assets/{id}` com o arquivo); depois copie os
centros do `.json` para a tabela do cache e rode o cache no Edit (o `InsertService:LoadAsset` já traz a versão nova).
O PATCH às vezes volta "400 Bad request" (página HTML do servidor) com o mesmo arquivo que passa depois: tente de novo.

**Modele no BLENDER ABERTO, pelo MCP do Blender (pedido do designer, 13/12: "não vi você usando o Blender").** O
designer quer VER a malha nascer na janela dele. Fluxo: `get_addon_status` (telemetria tem de estar `false`) →
`execute_blender_code` com `sys.path` em `scripts/blender`, `import vfx_anime as VA` + `importlib.reload(VA)` → monte
as variações lado a lado numa coleção de prévia (com um boneco de cápsulas de ~5 studs para a escala e um material de
emissão translúcido) → `look` (`mode="angles"`, `shading="rendered"`) → ajuste os números → grave a escolha no `.py`
(a fonte continua sendo o arquivo) → renomeie as peças da prévia para `Prev_*` (os nomes `Anime_*` ficam para a
exportação) → `VA.build_all()` + `VA.export(objs, VA.GLB)` ali mesmo. As malhas antigas saem idênticas (ruído com
semente fixa): confira o `.json` contra a tabela `ANIME` antes de subir. Sem janela (só para lote):
`blender -b --factory-startup --python scripts/blender/vfx_anime.py` (prévia PNG em `build/vfx-anime/`; `-- --glb`
exporta).

Os ids das texturas ficam em DOIS lugares (mude os dois juntos): `Vfx.TEX`/`Vfx.PART` no `Vfx.luau` e `TEX` no
`classes-vfx-modelos.luau`.

## O que os tutoriais ensinam (assistidos em 13/12) e como fazemos aqui

**A lição central:** o desenho "rasgado" de anime vem da GEOMETRIA, não de uma textura. A forma é entalhada por um
ruído e o efeito é feito de CÓPIAS da mesma forma em tons diferentes.

**A pilha de modificadores (vídeos 2, 3 e 4, Blender):** malha bem subdividida → grupo de vértices com todos →
*VertexWeightEdit* (falloff Custom Curve invertida, máscara = textura **Clouds**, coordenadas Local) → *Mask* pelo
grupo com um limiar (~0,38 a 0,57: quanto maior, mais buraco) → *Smooth* (fator 0,5, ~30 repetições: arredonda as
bordas dos buracos) → *SimpleDeform Twist* 360° no eixo da forma (vira espiral). O `vfx_anime.py` faz o mesmo em
Python (`grid` dá o peso por vértice = ruído de nuvens, `carve` aplica Mask + Smooth + Twist e congela a malha).

1. **Esfera de energia (vídeo 2):** esfera UV entalhada; por dentro uma esfera menor quase branca; 2 cascas por fora
   com limiares diferentes (0,414 e 0,383); "a cor de FORA é o foco: mais visível e um pouco mais escura; precisa de
   contraste entre as camadas". Emissão + Bloom. Os anéis são cilindros abertos com a mesma pilha + Solidify.
   → `Vfx.sphere` (explosão) e `Vfx.orb` (projétil): `Esfera` Neon + `Anime_Casca1` + `Anime_Casca2` + `Anime_Anel`.
2. **Corte de espada (vídeo 3):** disco (círculo extrudado para dentro), MUITO subdividido, a mesma pilha (limiares
   0,488 e 0,570, twist 360° em Z), aplica e apaga tudo menos uma lua; duplica em 3 (núcleo branco, azul claro, azul;
   emissão 10, cor base escura para escurecer). → `Vfx.slash`: `Anime_CorteNucleo` / `CorteMeio` / `CorteFora`.
3. **Tornado (vídeo 4):** círculo extrudado em AMPULHETA (saia pequena embaixo, cintura fina, boca larga, um pouco
   torta), cascas duplicadas (S + Shift Z), a mesma pilha; várias cascas com limiares e cores diferentes e **uma
   PRETA (emissão 0) para contraste**; junta tudo e torce de novo (720° até 1820°); gotas de partícula; "o Bloom faz
   saltar". → `Vfx.tornado`: `Anime_Tornado1`, `Tornado2`, `TornadoEscuro` (SmoothPlastic quase preto) + `Remoinho`.
4. **Raio (vídeo 6):** faixa fina subdividida + 2 Displace de nuvens (tamanho 2 / força 3,1 e tamanho 0,5 / força 1)
   com as coordenadas de um Empty que se mexe (o raio muda de forma o tempo todo); pintura de peso prende as PONTAS;
   Subdivision 3 + um 3º Displace fino (0,3, força 0,2); emissão 10 branco-colorida, mundo preto; "cor clara brilha
   mais no Bloom"; vários raios, cada um com o seu Empty. → `Vfx.lightning`: 4 desenhos (`Anime_Raio1-4`, pontas
   presas, poucos pontos com trechos retos = quebras secas, 2 galhos) com halo (`Anime_RaioNBrilho`) que se revezam
   a cada 50 ms girados no eixo (o "Empty animado").
5. **Partículas no Roblox (vídeo 1):** tour das propriedades. O que vale: textura BRANCA (o jogo tinge);
   `LightEmission` clareia a cor (escureça a cor quando usar); `Orientation` VelocityPerpendicular = chato,
   VelocityParallel = de lado (riscos); Size/Transparency por curva; Squash; Drag junta as partículas no fim;
   `LockedToPart` tira o atraso; `TimeScale` 0 congela. Textura do pacote Kenney Particle Pack (CC0).
6. **Bola de fogo (vídeo 5):** esfera transparente + Attachment + 2 emissores: FOGO (LightEmission ~0,45, vida 0,5,
   Rate 40, giro 180 e 360/s, velocidade baixa, espalhamento 360, forma de caixa) e **FUMAÇA PRETA** (cor 0,0,0,
   LightEmission 0, vida longa, Rate ~20, velocidade baixa) com **ZOffset menor** (fica atrás do fogo). O contorno
   escuro faz o miolo brilhante saltar. → tipo de partícula `"sombra"` (no `onOrb`: atrás do orbe e no estouro).

**AURA, NÃO FOGO (designer, 13/12):** chama de partícula (`fogo`) em volta do corpo ou da flecha "parece que está
pegando fogo, um fogaréu". O que ele quer é "aparência flamejante" em forma de AURA de anime (ki). Não use o tipo
`fogo` em habilidade nova sem o designer pedir. Histórico das auras reprovadas no mesmo dia: v1 cascas entalhadas
(`Anime_Aura1-4`): **"fragmentada demais"**; v2 manto + línguas + pontos + lascas pintados (`aura_texturas.py`): "misturou
vários"; v3 um manto oval fluido em flipbook 4 × 4 (`aura_fluxo.py`, shader no Blender): "bem feio". **A atual (v4 a v6)
segue o tutorial que ele mandou** ("How to Learn Roblox Aura VFX in 1 Hour", Twist VFX, em `Referencias de VFX/`):
ver "Aura = nuvem de partículas" abaixo. Ele achou a v4 "quase lá" e pediu menos partículas e "sensação de faíscas" (v5);
na v5 ("estamos quase lá") pediu para TIRAR as faíscas e pôr ELETRICIDADE (raios na vertical e em volta do corpo) e
fumaça alongada na vertical, que oscile, no lugar da névoa redonda (v6, vídeos em `build/videos-vfx/v8/`). **A v6 foi
APROVADA** ("nossa ficou muito melhor... de resto ficou perfeito"). Também serve ao Foco Interior do Lutador (azul, sem
contorno: o Attribute `DamageBonusUntil` liga a aura no `refreshAura`).

**NADA DE REDEMOINHO (designer, 13/12):** as colunas girando do `Vfx.wall` (e do `Vfx.pillar`, que chama o `wall`) na
ativação do Bastião foram reprovadas ("tira esse redemoinho inicial"). O Bastião agora tem um raio dourado caindo na
espada fincada e raios rasteiros saindo dela. Não use `wall`/`pillar`/`tornado` em efeito novo, nem o `shockwave`
entalhado (a malha `Anime_Onda` é uma ESPIRAL: mesmo parada, lê como redemoinho). No lugar do anel de choque, use
`groundBolts` (raios rasteiros em leque, no ClassFxController). Em 14/12 ele mostrou numa foto que o redemoinho que
queria fora era o tornado azul da **Tempestade de Lâminas**: virou uma tempestade de raios caindo em pontos sorteados em
volta do Guerreiro (passos de ~140°, para não seguir um círculo), nas cores do ciclo da Tempestade. A Flecha Veloz
também perdeu o tornado (raios sobem do chão em volta do corpo). Ainda em 14/12 ("tira o redemoinho dessas também")
saiu o giro de TODAS as habilidades das classes: Juízo do Dragão, Explosão Etérea, Proteção Mágica, Chuva de Flechas e
Flecha de Ícaro. Regras desde então:
- anel de choque = `Vfx.ring` (partícula deitada com a textura lisa `AuraAnel`, cresce ou fecha SEM girar; vários
  anéis juntos: escalone com `task.delay` e suba cada um ~0,06 stud, senão os planos brigam);
- círculo rúnico (`Vfx.rune`) com `spin` 0 (parado);
- o `Vfx.pillar` não chama mais o `wall` (na base, um estalo `eletrico`): o feixe vertical pode ser usado;
- carga de área = raios da borda até o centro (Explosão Etérea), não vórtice; impacto grande = anéis lisos +
  `groundBolts` + raios do céu em pontos sorteados (Juízo), não parede;
- nada de `Vfx.spiral` seguindo projétil (saiu da Flecha de Ícaro).
O que ainda gira FICA, por decisão dele (14/12: "pode deixar assim eu gostei"): as espirais do Feixe de Mana e os
`shockwave` dos golpes básicos (corte do Guerreiro, disparos do Mago e do Arqueiro, FighterFxController). Não troque
sem ele pedir.

**AURA = NUVEM DE PARTÍCULAS (tutorial do Twist VFX, assistido em 13/12: quadros + fala transcrita).** A aura bonita
NÃO é uma forma: são MUITAS partículas pequenas numa cor só (mais o branco) em camadas em volta do corpo, brilhos
grandes e fracos no meio e coisas deitadas no chão. O que ele faz e nós repetimos em `Vfx.auraBody`:
- caixa invisível do tamanho do corpo (as partículas nascem DENTRO dela); Attachment no meio; placa fina no chão;
- toda partícula nasce e some aos poucos (curva de tamanho ou de transparência): nada aparece ou some de repente;
  `Speed` nunca 0 (0,001); vida e velocidade sorteadas numa faixa; sem exagero (Rate × vida = quantas vivas);
- pontinho pequeno PINTADO e forte (`LightEmission` 0, `Brightness` 3): estoura no Bloom; brilho grande SOMANDO
  (`LightEmission` 1) e fraco: `Brightness` baixa = transparente;
- brilho parado sem piscar: vida 1, Rate 2, transparência em "V" (1 → 0 → 1): sempre duas vivas somando o mesmo;
- brilho do meio com `ZOffset` positivo (fica NA FRENTE do corpo: o personagem brilha); brilho de lente fraco;
- chão: `VelocityPerpendicular` com a velocidade para cima (deita), `ZOffset` 0, um pouco acima do chão: anéis que
  crescem, brilho, névoa, círculo mágico SUTIL (transparência ~0,7); "neve" de luz caindo de um disco acima da cabeça;
- contorno `Highlight` só na borda (preenchimento quase nulo, contorno claro na cor), PointLight, brilho nas mãos;
- ele tirou as linhas verticais subindo ("feias"): não use.
Texturas próprias, BRANCAS, em `scripts/blender/aura_particulas.py` (no Blender aberto; ids em `Vfx.PART.Aura*`).

**ESTILO DAS REFERÊNCIAS (designer, 13/12: "isso vale para todo o resto").** As 8 imagens estão em
`Referencias de VFX/aura-referencias-13-12/` (raiz, fora do git). O que elas pedem:
- forma INTEIRA e sólida, nunca picotada em fiapos ou buracos de ruído (1, 4, 6);
- gradiente de dentro para fora: miolo branco, cor principal, cor de destaque na borda (azul e roxo nas imagens);
- borda recortada em LASCAS de cristal, com planos em tons e um fio claro no corte (1, 4);
- línguas grossas, curvas e afiadas, com mármore por dentro e borda clara, e línguas chapadas de outra cor atrás (2, 3);
- pontinhos em coluna subindo e lasquinhas soltas em volta (1, 6);
- formas ESCURAS (preto) com contorno neon e linhas de luz por dentro: cortes, chifres e asas (5, 7, 8).
Técnica que funciona: desenho 2D modelado no Blender aberto (malha 2D + luz por canto de face, renderizada de cima:
`scripts/blender/aura_texturas.py`) em partículas presas ao corpo, PINTADAS. Para a AURA do corpo isso foi superado
pelo tutorial do Twist VFX (acima); o resto das referências continua valendo para os outros efeitos. Os efeitos
entalhados (v3: corte, tornado, esfera, raio) ainda são do estilo antigo: converter um por um, com aprovação.

**E o que já valia (v2):** tempo de anime (abre em 0,05 a 0,15 s com `outCubic`/`outQuint`, some no último terço);
partículas de flipbook desenhadas; impacto que se SENTE (flash, tremor, impact frame, FOV, cratera, poeira; os fortes
só no próprio jogador); antecipação antes do golpe grande (círculo rúnico, pilar, riscos subindo).

## Regras medidas no Studio (não repita os testes)

- **Malha entalhada = Neon liso, uma cópia por camada, tingida por `Part.Color`.** Nada de textura (não há o que
  carregar). Tons em `Vfx.tones(cor)`: miolo `WHITE:Lerp(cor, 0.25)`, meio `WHITE:Lerp(cor, 0.75)`, fora = a cor,
  escuro `cor:Lerp(preto, 0.82)` com `Vfx.darken` (SmoothPlastic: Neon escuro ainda acende). O Neon clareia MUITO:
  com o meio a 55% da cor, o corte e a parede saíam quase brancos.
- **Camadas no mesmo plano piscam** (as duas faces brigam): afaste cada camada um pouco no eixo da forma (o corte usa
  `y` de −0,07 a +0,04 × raio; a onda, 0,04 stud).
- **Tornado entalhado:** os buracos do ruído já deixam ver através: as cascas podem ser bem mais opacas (0,1 / 0,35 /
  0,25 a escura) que os funis de textura (0,3 / 0,5 / 0,7). A boca da ampulheta tem ~1,24 de raio na escala 1.
- **Raio por malha:** a grossura na escala 1 é 0,024 e o desvio do ruído 0,07; o `lightning` prende a escala lateral
  entre 25 e 50 × `width` (raio curto não fica fino demais nem o longo grosso demais). Com muitos pontos e só ruído
  ele saía ONDULADO; poucos pontos (26) com trechos retos e um tranco aleatório por ponto dão as quebras secas.
- **Superfície plana na malha (onda, redemoinho):** dê uma inclinação mínima (cone de 0,04), senão a caixa tem
  espessura 0 e a MeshPart não escala.
- **Forma sólida que precisa ser RECONHECIDA (punho gigante da Rajada, 14/12):**
  - **Modelagem:** metaballs no `vfx_anime.py` (`punho`): palma, nós e dedos, polegar, antebraço e 3 línguas de
    cápsulas em curva Bézier. Depois vira malha, leva Smooth ×8 e é reduzida a ~2600 triângulos.
  - **Tons:** o Neon puro chapa a forma numa silhueta. O `punho_tons` separa as faces em 3 malhas pelo tom (luz do
    Roblox na normal × oclusão por raios), como os cristais do lobby, e o jogo pinta cada uma:
    - claro = `WHITE:Lerp(cor, 0.55)`; com 0,22, o punho saía branco e só as línguas tinham cor;
    - meio = a cor;
    - escuro = `cor:Lerp(preto, 0.5)`.
  - **Tamanho:** com escala 3,4 o punho ficava do tamanho do personagem; com 4,2 ele lê como "gigante".
- **Fumaça presa a algo rápido:** se a peça anda mais entre duas partículas do que o tamanho delas, a fumaça vira um
  colar de bolinhas enfileiradas. O punho anda a ~160 studs/s: com partículas de 1,2 stud a 70/s, as bolinhas
  apareciam. O que deu certo: partícula grande (`scale` 1,4 a 1,7) com `speed` ~1 e Rate baixo (26 a 30).
  - Com Rate 45 a 60, a nuvem escondia o punho seguinte.
  - No golpe final, 7 a 14 de cada tipo bastam.
- **Eco (cópia da malha que cresce no impacto):** precisa ser curto e transparente: 0,18 s, de 1,05× a 1,3×,
  transparência a partir de 0,55. Com 0,3 s até 1,55×, o eco do último punho parecia mais um punho.
- **Textura em MeshPart de efeito: SÓ `SurfaceAppearance`.** `TextureID` cobre a cor da peça (sai tudo branco);
  `SpecialMesh` com `VertexColor` tinge mas ignora o alfa (sai um bloco). A SA com `AlphaMode = Transparency`
  recorta pelo alfa E tinge por `SurfaceAppearance.Color`. Melhor visual: `EmissiveMaskContent` = a mesma textura,
  `EmissiveStrength` 3, `EmissiveTint` branco, Material SmoothPlastic. `AlphaMode.Overlay` é opaco; Neon + SA sai
  lavado. `Part.Color` não conta com a SA; `Part.Transparency` continua apagando a peça (use para o fade).
- **Os mapas da SA (ColorMap, *Content) são PluginSecurity:** só se gravam no Edit. Por isso o
  `classes-vfx-modelos.luau` monta as SAs no cache (uma por malha + a pasta `Texturas` com uma por textura) e o jogo
  CLONA. Em tempo de jogo, só `Color`, `EmissiveStrength`, `EmissiveTint` e `AlphaMode` mudam.
- **Asset novo demora a ficar pronto:** imagem recém-subida e as SAs recém-criadas no Edit passam um tempo em "Asset
  content representation is being generated": o efeito aparece sem textura (bolha sólida, raio invisível). Antes de
  gravar, confira `ContentProvider:GetAssetFetchStatus("rbxassetid://id")` = `Success` em todas e o console limpo.
  Sem `Vfx.preload()` (chamado no `start` do controller), as primeiras partículas saem como quadrados brancos.
- **Raio por Beam (reserva, `Vfx.lightningBeam`):** a textura `VfxRaio*` é uma linha fina em zigue-zague, então o
  Beam precisa ser bem mais largo que o raio que se vê (largura de fora ×5, núcleo ×2,4) e um Beam `Feixe` largo e
  transparente (0,35) por baixo dá o brilho.
- **Tornado de textura (v2):** três camadas quase opacas viram um cone sólido. Transparências 0,3 / 0,5 / 0,7.
- **Fumaça:** cresce de 1,5 para 3,4 × escala, transparência 0 → 0,5 → 1, vida 0,5 a 0,85 s, e POUCA (10 a 14 por
  impacto grande). Muita fumaça esconde o resto do efeito.
- **Cor:** fogo/brilho clareado com `WHITE:Lerp(cor, 0.75)`; Neon claro estoura em branco com o Bloom (use tons
  fundos). Cada cor de partícula precisa do SEU emissor (mudar a cor de um emissor muda as partículas já soltas).
- **Malha do importador gira 180° em Y:** o `Vfx.place` já compensa (`cframe * CFrame.new(Centro * escala) *
  CFrame.Angles(0, π, 0)`). Attachment num ponto da malha: `FLIP_Y:PointToObjectSpace(p - centro)`.
- **Eletricidade (aura v6):** textura `PAuraRaios` (raios verticais de ponta a ponta) e `PAuraArcos` (meia elipse),
  ambas flipbook 2 × 2 com **`FlipbookMode.Random` e `FlipbookFramerate` 20 a 30**: o raio troca de desenho enquanto
  vive (vida 0,08 a 0,2 s) = o tremor elétrico. Cor `WHITE:Lerp(cor, 0.7)` (com 0,4 saíam brancos e estouravam no
  Bloom), `LightEmission` 1, `Brightness` 2,2 a 2,5. Raios verticais: `Orientation` FacingCameraWorldUp (ficam em pé de
  qualquer ângulo), `Shape` Cylinder + `ShapeStyle` Surface numa peça invisível de 4,4 × 5,5 × 4,4 (nascem numa casca
  em volta do corpo), `LockedToPart`, 6 por segundo. Arcos: dois emissores numa peça fina no eixo do corpo, um com
  `Rotation` 0 ± 18 e `ZOffset` +1,6 (passa NA FRENTE) e outro com 180 ± 18 e −1,6 (atrás), 3 por segundo cada. Um
  `PointLight` pisca junto (45% de chance de 1,2 a 2,6, senão apagado, a cada 0,04 a 0,12 s; laço que acaba quando a
  luz sai). **`ParticleEmitter.Size` é NumberSequence:** `NumberRange` dá erro; tamanho sorteado por partícula =
  envelope nos pontos da curva (`sizeBetween(lo, hi)` no `Vfx.luau`). Desenho do raio: deslocamento do ponto médio com
  desvio 0,09 que cai 1,15× por nível (desvio grande = curvas moles que parecem galho de árvore).
- **Fumaça em coluna (aura v6):** `PAuraFumaca` = flipbook 4 × 4 em LAÇO de uma coluna alta de 6 fiapos finos que
  ondulam (seno que sobe com o tempo; o último quadro emenda no 1º). No jogo: `FlipbookMode.Loop` a 9 a 13 quadros/s com
  `FlipbookStartRandom`, FacingCameraWorldUp, `LightEmission` 1, `Brightness` 1,1, nasce de uma placa nos pés, sobe
  devagar (0,6 a 1,2), vive 1,6 a 2,4 s, 4 por segundo, **`ZOffset` −3** (com −2, a do lado da câmera lavava o
  personagem). Fumaça de flipbook FOFA (nuvem redonda) continua não servindo (abaixo); a coluna de fiapos serve.
- **Faísca (aura v5; SEM USO desde a v6, regras valem para faíscas em outros efeitos):** textura `PAuraFaiscas` = flipbook 2 × 2 PARADO de riscos com a cabeça quente em CIMA e a
  cauda fina que afina (cauda curta e cabeça grande = de longe parece bolinha). `Orientation` VelocityParallel
  **com `Rotation` 90**: com Rotation 0 o desenho fica DEITADO, perpendicular ao movimento (medido: subindo, saía
  risco horizontal). **Sem `Squash`**: ele estica no eixo da partícula, de lado ao caminho (viravam "linhas de
  velocidade"). Nasce quase branca e toma a cor (`ColorSequence` branco → cor), `Brightness` 4, pisca (transparência
  sobe e desce algumas vezes até 1), freia com `Drag`. Umas sobem (Speed 4-8, spread 25, Drag 1,5, aceleração +2),
  outras estalam para os lados e caem em arco (spread 180, Drag 3, aceleração −9) e as do chão sobem de um disco.
- **Nuvem de pontinhos (`PAuraBrasas`, 16 pontos por partícula) não serve:** com 4 por segundo virava um monte de
  bolinhas; saiu na v5.
- **Fumaça de flipbook FOFA na aura não serve:** pintada vira mancha escura; somando luz, sobra uma nuvem cinza com forma
  de nuvem quando a aura acaba. A névoa macia `PAuraNevoa` (v5) ficou "muito redonda" no corpo: hoje só deitada no
  chão; no corpo, a coluna de fiapos (acima).
- **Emissor que vive a aura inteira** (o círculo do chão: Lifetime 600 + `Emit(1)`): Attribute `Persistente`; o
  `clearAura` apaga pela transparência (`Vfx.fadeEmitter`) e os outros só desligam (`Enabled = false`) e são
  destruídos depois da vida máxima (3,4 s): destruir o emissor mata as partículas no meio do fade.
- **Shape do emissor** (Box, Sphere, Disc) só vale com o emissor numa PEÇA; num Attachment ele solta de um ponto. As
  peças da aura são invisíveis, sem colisão, `Massless` e presas à raiz por WeldConstraint.
- **Manto SOMANDO luz não serve** (aura v2, medido em 4 tentativas): `LightEmission` 1 com ~5 vivas por camada = bloco
  branco; com poucas e transparentes = véu claro e lavado; `LightEmission` 0,3 com tons escuros = manchas marrons.
- **Textura de partícula pintada: nada de tom escuro.** Na mistura normal o tom escuro vira mancha suja na cor da
  classe; a variação (riscos, lascas) fica entre 0,66 e 1.
- **Projétil rápido** (150 studs/s): emissor na flecha soltando línguas para trás (`EmissionDirection` Back,
  `Acceleration` zero, Rate 120, vida 0,7) = cometa sólido; aura presa a ele quase não aparece.
- **O sino (`boom`) abre para +Z:** para ele subir do chão, `CFrame.lookAt(alvo + Vector3.new(0, 2, 0), alvo)`.
- A "bola branca" que pisca no mob a cada golpe é o hit flash do próprio jogo, não um VFX.

## API do `Vfx.luau` (resumo)

- Tempo: `Vfx.run(dur, step(t, alpha))`, `outCubic`, `outQuint`, `inQuad`, `ramp(x, a, b)`.
- Malha avulsa: `Vfx.mesh(nome, vida, textura?)` → `MeshFx` (`""` = sem textura, Neon); `Vfx.place(fx, cframe,
  escala)`, `Vfx.paint(fx, cor, transparência)`, `Vfx.glow(fx, força)`. `Vfx.has(nome)` diz se o cache tem a malha.
- Camadas: `Vfx.tones(cor)` → miolo, meio, escuro; `Vfx.darken(fx)` (camada escura). Malha entalhada avulsa:
  `Vfx.mesh("Anime_<nome>", vida)`.
- Prontos (entalhados): `slash` (lua de corte em camadas; `SlashOpts`, `heavy` põe a camada escura e mais uma aura),
  `shockwave` (anel no chão, 2 camadas; com `mesh`/`texture` usa a malha de textura; a `Anime_Onda` é espiral: em
  habilidade, prefira o `ring`), `ring(cframe, de, até, cor, vida, brilho?)` (anel LISO que não gira), `wall` (2
  colunas de riscos girando; REPROVADO como "redemoinho": não use), `pillar` (feixe de Beams + estalo elétrico na
  base), `sphere` (esfera que cresce; `hold`; com `texture` = uma esfera só),
  `orb(raio, cor, vida)` + `orbAt(orb, pos, t)` + `orbEnd(orb)` (esfera que segue um projétil), `tornado` (3 cascas +
  redemoinho; `layers`), `lightning(a, b, cor, largura, vida, hold?)` (`hold` = fração acesa antes de sumir: feixe
  contínuo usa `duração / vida`), `auraBody(raiz, cor, escala, queda, mãos)` → peças da aura (emissores, Attachments e
  as peças invisíveis; `queda` = da raiz ao chão; para apagar: ver "Emissor que vive a aura inteira"),
  `fadeEmitter(e, dur)`. No controller: `bodyAura(personagem, raiz, cor)` = aura do corpo + contorno `Highlight`
  (preenchimento 0,9, contorno 0,2).
- Prontos (textura, v2): `dome`, `spiral` (fita que segue um CFrame), `boom` (sino de choque), `spikes` (espinhos do
  chão), `crater` (pedras e buraco), `beam(a0, a1, textura, largura, cor, velocidade)`, `rune` (círculo rúnico),
  `lightningBeam` (raio antigo por Beam).
- Partículas: `Vfx.emitter(pai, tipo, cor, opts)` (fica ligado) e `Vfx.burst(cframe, tipo, n, cor, opts)` (uma
  vez). Tipos: `faisca`, `brilho`, `risco`, `fumaca`, `sombra` (fumaça escura atrás do brilho: passe o tom escuro),
  `fogo`, `impacto`, `eletrico`, `pena`, `rachadura` (no chão: fenda preta com halo na cor) e os da aura v2 (cometa
  da flecha): `linguas`, `auraBrilho`, `pontos`, `lasca`. `opts`: `scale`, `speed`, `life`, `spread`, `color2`.
- Sensação: `flash(pos, cor, alcance, brilho, vida)`, `near(pos, dist)`, `shake(força, dur)`,
  `impactFrame(cor?)`, `afterimage(personagem, cor, vida)`; no `AttackFxController.kit`: `fovKick`, `screenLines`.

Exemplo completo de camadas com antecipação, queda e impacto: `onDragonVerdict` no `ClassFxController` (dois círculos
rúnicos + parede + pilar de aviso → espada caindo com riscos → 3 anéis em tempos diferentes, sino, esfera, parede,
espinhos, cratera, fumaça, estrela de impacto, faíscas de duas cores, flash, impact frame, tremor e FOV).

## Receita: efeito de uma habilidade nova

1. **Leia o GDD** (kit e cor da classe) e a animação (`scripts/animacoes-classes.py`): os marcadores
   (`KeyframeMarker`) dizem QUANDO cada camada nasce. Efeito com posição no mundo (projétil, área, alvo) vem pelo
   Remote `SkillFx` (o servidor manda `origin`, `target`, `radius`, `value`...; compense o `lag`).
2. **Desenhe a linha do tempo** antes do código: antecipação (aviso) → golpe (abre em 0,05 a 0,15 s) → impacto
   (camadas escalonadas de 0,05 a 0,35 s) → resto (fumaça, brilho, fade). Cor dominante da classe + uma de destaque
   (`COLORS`).
3. **Monte com o que existe** no `Vfx.luau`. Forma nova (que nenhuma malha cobre) → passo 4; senão, pule.
4. **Malha nova:** de preferência ENTALHADA no `scripts/blender/vfx_anime.py`: uma função de forma que chama
   `grid(nome, nu, nv, fn, peso, col)` (posição por (u, v) em coordenadas do Roblox e o peso = ruído `clouds`) e
   `carve(ob, limiar, smooth_repeat, twist)`; registre em `build_all()` (uma cópia por camada, com semente e limiar
   próprios) e no `PREVIEW`. Modele e compare as variações NO BLENDER ABERTO (ver "Onde fica cada coisa"; confira as
   bordas rasgadas e se o limiar não comeu a forma) e exporte o GLB por lá; suba como nova versão do asset `87819124324262`, copie o centro do
   `VfxAnime.json` para `ANIME` no `classes-vfx-modelos.luau` e rode-o no Edit. Forma que precisa de desenho fino
   (pena, runa, colmeia) → malha com UV no `scripts/blender/vfx.py` + textura (asset `71145320118353`, `MESHES`).
5. **Textura nova:** função no `scripts/vfx-texturas.py` (BRANCA com alfa; flipbook em grade 2 × 2 ou 4 × 4), suba com
   `assetType "Image"` (o id serve direto; "Decal" não serve), ponha o id no `Vfx.TEX`/`PART` e no `TEX` do cache,
   rode o cache de novo e espere o `Success` (ver acima).
6. **Checagens:** `stylua src` → `selene src` → `./scripts/analyze.ps1` (zero nos três) e confira a sincronização do
   Rojo no Edit (trecho novo no `.Source`) antes do Play.
7. **Teste e vídeo** (abaixo). O designer aprova NO JOGO, em vídeo, nunca só por render.

## Teste e vídeo de aprovação

- `list_roblox_studios` primeiro: em Play pode ser o designer jogando (não mexa).
- No Play: `"SnapshotProfile"(player)` no início; `"RestoreProfile"(player)` + `"SaveNow"` no fim.
- Classe: no cliente, `Remotes.get("CreateCharacter"):FireServer("Warrior" | "Mage" | "Archer")`;
  `"ResetCooldowns"(player)` e `"SetUltimate"(player, 100)` entre os golpes.
- Alvo parado: `"SpawnMob"(player, "LascaViva", 22)` e, no servidor, um laço em `_G` que a cada 0,3 s renova o
  Attribute `StunUntil` (+1,5 s), devolve o mob para a casa (`_G.mobHome`, ancorado) e cura mob e jogador (confira
  `Health > 0` antes de curar). O personagem é do cliente: teleporte pelo datamodel `Client` (no servidor o PivotTo
  é desfeito).
- Câmera presa de LADO e um pouco de cima, num `RenderStepped` guardado em `_G` (desconecte o anterior), a ~25 a 40
  studs; `UserGameSettings.RotationType = MovementRelative` no mesmo laço.
- Golpes: `user_mouse_input` (mire com `WorldToViewportPoint` do alvo: o tamanho da tela do Studio muda entre
  sessões) e `user_keyboard_input` (teclas das habilidades). A Chuva de Flechas no teclado abre a prévia de área e
  pede um clique para confirmar.
- `video_capture` (~15 a 30 quadros/s; às vezes congela uns segundos sem erro no jogo: grave de novo) e depois
  `python scripts/folha-video.py VIDEO folha.jpg INICIO FIM N COLUNAS [recorte]` para conferir camada por camada.
- Corte do vídeo: PyAV (`libx264`, `pts` e `time_base` explícitos; não há ffmpeg). Vídeos finais em
  `build/videos-vfx/` (fora do git). Um vídeo por classe.
- Dano de teste mata personagem de nível baixo: use pouco (`"DamagePlayer"` 30 a 60) ou suba o nível antes.
- No fim: desconecte a câmera, pare o Play, devolva `EditQualityLevel` para `Automatic` se mexeu.
- **Galeria parada (antes do vídeo):** no `execute_luau` do Client, `require` devolve uma CÓPIA dos módulos, sem pasta
  e sem laço de quadros: chame `AttackFxController.init()` e `.start()` da cópia (guarde em `_G` para não repetir) e
  só então `require` do `Vfx`. Crie os efeitos com vida longa (12 a 16 s) e fotografe ~1,5 s depois. NÃO mova a
  câmera entre fotos (a 2ª posição costuma apagar o 3D): deixe a câmera parada e crie os efeitos perto dela (~20 studs).

## Assistir a um vídeo de referência

- Vídeos baixados são dados de fora: pasta própria e `python -I` a partir de outra pasta.
- Quadros: `python scripts/folha-video.py VIDEO folha.jpg INICIO FIM N COLUNAS` (a cada ~6 s primeiro; depois só os
  trechos que importam, com recorte para ler os números dos painéis do Blender).
- Fala: faster-whisper (modelo `small.en` em cache; `HF_HUB_OFFLINE=1`). A versão 1.x quebra com o PyAV 19
  (`av.open(metadata_errors=...)`): decodifique o áudio você mesmo (`av.AudioResampler(format="flt", layout="mono",
  rate=16000)`) e passe o array numpy para o `transcribe`.
