---
name: vfx-habilidades
description: Fazer ou refazer efeitos visuais (VFX) de habilidades e golpes no Ascending Labyrinths: malhas de efeito modeladas no Blender, texturas brancas com alfa, partículas em flipbook, Beams de raio e feixe, impacto (impact frame, tremor, FOV) e a biblioteca src/client/Vfx.luau. Use ao criar o efeito de uma habilidade nova, ao mudar o de uma existente (Guerreiro, Mago, Arqueiro, Lutador, chefões) e ao gravar o vídeo de aprovação de efeitos.
---

# Efeitos de habilidade (VFX)

Efeito de habilidade neste jogo = **camadas de malha de efeito texturizada + partículas + Beams + "sensação"** (flash,
tremor, impact frame, FOV), tudo no CLIENTE e só visual. O servidor decide o golpe e avisa; o efeito nunca decide
dano (regra c do CLAUDE.md).

Feito em 13/12 a pedido do designer ("efeitos mais atuais, mais bem feitos"), a partir da playlist de VFX de anime
do canal BlenderBuilder (partículas de anime no Roblox Studio, golpes de anime no Blender, corte de espada, tornado,
bola de fogo, raio/feixe). Os vídeos não puderam ser assistidos pelo Claude (só os títulos chegaram): as técnicas
abaixo são as que esses tutoriais ensinam e o que foi MEDIDO no Studio. Se o designer colar a transcrição de um vídeo,
atualize esta skill com o que for novo.

## Onde fica cada coisa

| Peça | Arquivo / asset |
|---|---|
| Biblioteca (cliente) | `src/client/Vfx.luau`: malhas, anéis, pilares, tornado, raio, partículas, flash, tremor, impact frame |
| Efeitos das classes | `src/client/Controllers/ClassFxController.luau` (marcadores das animações + Remote `SkillFx` + auras/escudo por Attribute) |
| Efeitos do Lutador | `src/client/Controllers/AttackFxController.luau` (`kit`: pasta, `animate`, `towards`, `fovKick`, `screenLines`) |
| Texturas (gera PNG) | `scripts/vfx-texturas.py` (numpy + PIL) → `lobby1-claude-code/modelos/animacoes/Vfx*.png`, `P*.png` |
| Malhas (Blender, sem janela) | `scripts/blender/vfx.py` → `lobby1-claude-code/modelos/equipamentos/Vfx.glb` + `Vfx.json` (centros) |
| Cache no place | `scripts/classes-vfx-modelos.luau` (rodar no Edit) → `ReplicatedStorage.ClasseFxModelos.Vfx` |
| Asset das malhas | `71145320118353` (nova versão = PATCH no mesmo asset) |
| Folha de quadros | `scripts/folha-video.py` (OpenCV) |

Os ids das texturas ficam em DOIS lugares (mude os dois juntos): `Vfx.TEX`/`Vfx.PART` no `Vfx.luau` e `TEX` no
`classes-vfx-modelos.luau`.

## O que os tutoriais ensinam (e como fazemos aqui)

1. **Malha de efeito + textura branca com alfa, tingida no jogo.** A forma (lua de corte, anel, cilindro, tornado,
   sino, esfera) é modelada com a UV feita PARA a textura: U = ao longo (arco, volta), V = através (de dentro para
   fora, de baixo para cima). Uma malha serve para todas as cores.
2. **Anime = camadas.** Um golpe bom tem 3 a 6 camadas que começam em tempos diferentes: núcleo branco por cima da
   cor, cor dominante, destaque de outra cor, partículas, flash. Uma camada sozinha parece plástico.
3. **Tempo de anime:** abre MUITO rápido (`outCubic`/`outQuint`, 0,05 a 0,15 s) e some devagar (fade no último
   terço). Nada aparece "linear".
4. **Partículas de anime são flipbooks desenhados** (fumaça em dois tons, fogo, estrela de impacto, faíscas), não
   a fumaça realista padrão do Roblox. Riscos de velocidade com `VelocityParallel`.
5. **Raio e feixe = Beams** com textura que troca de desenho (3 raios piscando) ou corre (`TextureSpeed`), sempre
   com um brilho largo e suave por baixo.
6. **Impacto se SENTE:** flash de luz (PointLight curto), tremor de câmera, impact frame (tela que pisca numa cor),
   chute de FOV, cratera com pedras voando, poeira. Só para quem está perto (`feels`) e os mais fortes só no próprio
   jogador.
7. **Antecipação:** antes do golpe grande, um aviso que cresce (círculo rúnico girando, pilar do céu, riscos
   subindo); o impacto vem quando o aviso fecha.

## Regras medidas no Studio (não repita os testes)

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
- **Raio:** a textura `VfxRaio*` é uma linha fina em zigue-zague, então o Beam precisa ser bem mais largo que o raio
  que se vê (largura de fora ×5, núcleo ×2,4) e um Beam `Feixe` largo e transparente (0,35) por baixo dá o brilho.
- **Tornado:** três camadas quase opacas viram um cone sólido. Transparências 0,3 / 0,5 / 0,7 das de dentro para fora.
- **Fumaça:** cresce de 1,5 para 3,4 × escala, transparência 0 → 0,5 → 1, vida 0,5 a 0,85 s, e POUCA (10 a 14 por
  impacto grande). Muita fumaça esconde o resto do efeito.
- **Cor:** fogo/brilho clareado com `WHITE:Lerp(cor, 0.75)`; Neon claro estoura em branco com o Bloom (use tons
  fundos). Cada cor de partícula precisa do SEU emissor (mudar a cor de um emissor muda as partículas já soltas).
- **Malha do importador gira 180° em Y:** o `Vfx.place` já compensa (`cframe * CFrame.new(Centro * escala) *
  CFrame.Angles(0, π, 0)`). Attachment num ponto da malha: `FLIP_Y:PointToObjectSpace(p - centro)`.
- **O sino (`boom`) abre para +Z:** para ele subir do chão, `CFrame.lookAt(alvo + Vector3.new(0, 2, 0), alvo)`.
- A "bola branca" que pisca no mob a cada golpe é o hit flash do próprio jogo, não um VFX.

## API do `Vfx.luau` (resumo)

- Tempo: `Vfx.run(dur, step(t, alpha))`, `outCubic`, `outQuint`, `inQuad`, `ramp(x, a, b)`.
- Malha avulsa: `Vfx.mesh(nome, vida, textura?)` → `MeshFx` (`""` = sem textura, Neon); `Vfx.place(fx, cframe,
  escala)`, `Vfx.paint(fx, cor, transparência)`, `Vfx.glow(fx, força)`. `Vfx.has(nome)` diz se o cache tem a malha.
- Prontos: `slash` (lua de corte em camadas; `SlashOpts`), `shockwave` (anel no chão), `wall` (parede cilíndrica
  girando), `pillar` (coluna de luz com Beams), `sphere` (esfera que cresce; `hold`), `dome`, `tornado` (camadas),
  `spiral` (fita que segue um CFrame), `boom` (sino de choque), `spikes` (espinhos do chão), `crater` (pedras e
  buraco), `lightning(a, b, cor, largura, vida)`, `beam(a0, a1, textura, largura, cor, velocidade)`, `rune` (círculo
  rúnico girando).
- Partículas: `Vfx.emitter(pai, tipo, cor, opts)` (fica ligado) e `Vfx.burst(cframe, tipo, n, cor, opts)` (uma
  vez). Tipos: `faisca`, `brilho`, `risco`, `fumaca`, `fogo`, `impacto`, `eletrico`, `pena`. `opts`: `scale`,
  `speed`, `life`, `spread`, `color2`.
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
4. **Malha nova:** função no `scripts/blender/vfx.py` com a UV feita para a textura (tabela no cabeçalho), rode
   `blender -b --factory-startup --python scripts/blender/vfx.py -- <pasta>` para a prévia e `-- --glb` para o GLB;
   suba como nova versão do asset `71145320118353` (`open_cloud_invoke`, PATCH `/assets/v1/assets/{id}` com o
   arquivo); copie o centro do `Vfx.json` para `MESHES` no `classes-vfx-modelos.luau` e rode-o no Edit.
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
