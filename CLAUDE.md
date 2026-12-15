# Ascending Labyrinths

RPG cooperativo de runs com labirintos, feito no Roblox.
**Antes de qualquer decisão de gameplay, consulte [docs/GDD-resumo.md](docs/GDD-resumo.md)** (resumo do design).
Se o design não cobrir algo, pergunte em vez de inventar.

## Stack

| Ferramenta | Versão | Papel |
|---|---|---|
| Luau (`--!strict`) | – | Linguagem. Sem roblox-ts. |
| Rokit | 1.2.0 | Gerenciador de toolchain. Versões fixadas em `rokit.toml`. |
| Rojo | 7.7.1 | Sincroniza `src/` (disco) → Roblox Studio. |
| StyLua | 2.6.0 | Formatação (`stylua.toml`). |
| Selene | 0.32.0 | Lint (`selene.toml`, `std = "roblox"`). |
| luau-lsp | 1.70.1 | Tipos: extensão do VS Code (editor) + CLI no Rokit (`scripts/analyze.ps1`, projeto inteiro). |

Ambiente: **Windows nativo** (PowerShell). O Roblox Studio e o Claude Code rodam no mesmo SO, sem WSL.

## Comandos do dia a dia (na raiz do projeto)

```powershell
rokit install                     # instala as ferramentas do rokit.toml (clone novo / outra máquina)
rojo serve                        # sync ao vivo; no Studio: plugin Rojo > Connect
stylua src                        # formata
stylua --check src                # só verifica (CI / antes do commit)
selene src                        # lint
./scripts/analyze.ps1             # checagem de tipos do projeto inteiro (luau-lsp analyze); exit 0 = sem erros
rojo sourcemap default.project.json -o sourcemap.json   # sourcemap manual (o luau-lsp já gera sozinho)
rojo build -o build/place.rbxl    # gera um place offline (build/ fica fora do git)
```

## Estrutura

```
src/
  server/   -> ServerScriptService            (scripts do servidor)
  client/   -> StarterPlayer/StarterPlayerScripts (scripts do cliente)
  shared/   -> ReplicatedStorage/Shared        (módulos usados pelos dois lados)
    Types.luau      tipos compartilhados
    Balance/        TODOS os números de balanceamento (combate, classes, habilidades, mobs, progressão, andares,
                    equipamentos: Balance/Gear, forja/fortalecimento: Balance/Forge, gemas: Balance/Gems,
                    torres: Balance/Towers = nível, acesso, chave, força, recompensa, chefão, mobs e a MARCA de cada torre,
                    que fecha o nome das peças: "Luvas de Osso")
    Formulas.luau   fórmulas puras (dano, defesa, crítico, XP...): servidor decide, cliente só mostra
    Remotes.luau    RemoteEvents com nome tipado (servidor cria; cliente espera)
    GearInfo.luau / GearSnapshot.luau  textos das peças e gemas e o formato do Attribute GearData (peças, slots e
                    as pilhas de gemas e Removedores do baú)
    Story/          textos da história: Chronicles (as falas das Crônicas do Observador, copiadas do documento do
                    designer em docs/), Npcs (os NPCs do lobby) e Dialogues (falas da missão e de "nada novo");
                    as etapas e números da missão ficam em Balance/Missions
  server/Main.server.luau   bootstrap: init() de todos os serviços, depois start()
  server/Services/          um serviço por sistema (combate, inimigos, boss, andares, puzzle, run, vida,
                            equipamento = GearService, gemas = GemService, forja = ForgeService, história =
                            StoryService, missão = MissionService, NPCs do lobby = NpcService...)
  server/Dungeon/           MazeGenerator (layout puro por seed) e RoomBuilder (peças)
  server/Enemies/           EnemyFactory (modelo greybox) e Telegraph (avisos de ataque e quem é atingido)
  client/Main.client.luau   bootstrap dos controllers (mesmo padrão)
default.project.json  mapeamento acima (Rojo)
```

Números de balanceamento ficam só em `src/shared/Balance/`, nunca espalhados pelo código.

Convenção de nomes do Rojo (o sufixo define a classe da instância):

| Arquivo | Instância no Studio |
|---|---|
| `Nome.server.luau` | `Script` (roda no servidor) |
| `Nome.client.luau` | `LocalScript` (roda no cliente) |
| `Nome.luau` | `ModuleScript` (só roda quando alguém dá `require`) |
| `pasta/init.luau` | a própria pasta vira um `ModuleScript` |

Requires: no servidor, `require(ReplicatedStorage.Shared.X)`. No cliente, use
`ReplicatedStorage:WaitForChild("Shared"):WaitForChild("X")`, porque a replicação pode ainda não ter terminado.

## REGRAS PERMANENTES

a) **Os arquivos em `src/` são a fonte da verdade.** NUNCA editar scripts direto no Studio, nem pelo MCP:
   o Rojo sobrescreve. Código se escreve nos arquivos.

b) **O MCP do Roblox Studio (`Roblox_Studio`) serve para:** rodar playtests, ler o console, inspecionar a árvore
   do jogo, executar Luau de diagnóstico e montar o mundo (peças, modelos, assets). **Nunca** para criar ou
   alterar scripts.

c) **O servidor tem autoridade.** Dano, XP, drops, Gold e inventário são decididos só no servidor. O cliente só
   envia intenções e mostra resultados. Todo `RemoteEvent`/`RemoteFunction` é validado no servidor (tipo,
   faixa de valores, distância, cooldown, se o jogador pode fazer aquilo).

d) **Todo arquivo `.luau` começa com `--!strict`**, com tipos explícitos em funções públicas.

e) **Depois de mudar código:** `stylua src` → `selene src` → `./scripts/analyze.ps1` (zero erros nos três) →
   playtest pelo MCP → checar o console.

f) **Commits pequenos**, no padrão Conventional Commits (`feat:`, `fix:`, `chore:`, `refactor:`, `docs:`, `test:`).

g) **Anote o tipo dos serviços:** `local Players: Players = game:GetService("Players")`. Sem a anotação, o
   luau-lsp infere `any` e deixa passar erros como `Players.LocalPlayer.Nome` (validado no setup).

## Fluxo com o MCP do Studio

- Antes de usar o MCP: `rojo serve` rodando **e** plugin Rojo > Connect no Studio. Sem o Connect, o Studio não
  tem os scripts (`ServerScriptService`/`ReplicatedStorage` vazios) mesmo com o servidor no ar.
- Toda ferramenta pede `studio_id`: obtenha com `list_roblox_studios`.
- Playtest: `start_stop_play(true)` → `get_console_output` → `start_stop_play(false)`.
- Conferir a sincronização sem playtest: `script_read` no caminho da instância (ex.: `game.ReplicatedStorage.Shared.Config`).
- `save_place` só funciona depois que o place foi salvo uma vez manualmente (Arquivo > Salvar no Roblox / em arquivo).
  Cada `save_place` cria uma versão no histórico do place: use só quando fizer sentido, não a cada edição.
- **Lobby 1 (Abismo de Áuren), em construção:** design e plano por fases em `lobby1-claude-code/` (comece pelo
  `BRIEFING-LOBBY1.md`). A geometria fica em `Workspace/Lobby1` e é montada pelo MCP: vive SÓ no place (o Rojo não
  mapeia o Workspace), então o backup são as versões do place (`save_place` no início e no fim de cada fase; v97 =
  antes do Lobby 1, v100 = blockout da Fase 1). Peça temporária do blockout tem o Attribute `Blockout = true`. Os
  scripts do lobby (efeitos, estados por jogador, prompts) seguem a regra (a): ficam em `src/`. As peças com função
  (spawn, portais, loja, forja, NPCs, bonecos de treino) continuam geradas por código, nos lugares do blockout:
  constantes em `LobbyService`, `NpcService` e `Balance/Training`. **Mudou a geometria? Mude essas constantes junto.**
  O `SpawnLocation` do place fica invisível no Círculo Rúnico (o personagem carrega nele e o spawn provider o leva ao
  ponto do lobby).
  - **A caverna é Terrain** gerado por `scripts/lobby1-terreno.luau` (rodar no datamodel Edit pelo MCP; reescreve
    TODO o Terrain da região, então edição manual de Terrain ali se perde). Não há mais Baseplate: o chão é o Terrain
    (y ≈ 0,1; sob as lajes do Piso de Áuren, −0,5). Versões do place: v107 = Fase 2.
  - Terrain por `WriteVoxels` (medido): no sólido, a superfície fica em centro da célula + ocupação × 4 (ocupação =
    distância ÷ 4); na água, a ocupação é o nível dentro da célula. Região fora da grade de 4 studs NÃO lança erro:
    só registra no console e não grava nada (confira o console ou faça `assert` do alinhamento).
  - **Iluminação por lugar:** o `Lighting` vale para o mundo inteiro, então o `client/Controllers/LightingController`
    aplica `client/LightingPresets` (Lobby1 fora da run, Tower dentro, pelo Attribute InRun). Os números de verdade
    ficam no preset; o `Lighting` do place só espelha o Lobby1 para o modo Edit. Luzes do lobby em
    `Workspace/Lobby1/Luzes` (13 luzes: feixe, cristais, ouro de Áuren). v110 = Fase 3.
  - **Capturas com luz:** a iluminação (sistema unificado, `LightingStyle = Soft`) leva alguns segundos para se
    refazer depois que a câmera muda de lugar. A `screen_capture` com `camera_position` fotografa ANTES disso (sai
    tudo preto, só Neon aparece). Jeito certo: `workspace.CurrentCamera.CFrame = ...`, `task.wait(7)` no mesmo
    `execute_luau`, depois `screen_capture` SEM câmera. Para ver Bloom, suba `settings().Rendering.EditQualityLevel`
    (devolva para `Automatic` no fim: é configuração do Studio do Filipe).
  - **Formações de rocha (Fase 4):** o `generate_mesh` do MCP NÃO funciona (recusa com "Model generation should only
    be called from the server", no Edit e no Play). Caminho que funciona: `scripts/lobby1-formacoes.py` gera as malhas
    low-poly (GLB, 1 unidade = 1 stud) → upload pelo `open_cloud_invoke` (asset `106755483997689` na conta do Filipe)
    → modelos em `ServerStorage.Lobby1Modelos.Formacoes` → `scripts/lobby1-formacoes.luau` espalha com semente fixa
    em `Workspace/Lobby1/Formacoes` (refaz tudo ali; respeita avenida, arcos, cruzamento, rampas e os pontos com função).
    v113 = Fase 4. Upload: a pasta aprovada no MCP Permissions precisa ser a pasta EXATA do arquivo (aprovar
    `modelos` não liberou `modelos/formacoes`). O mesmo caminho serve para os FBX do Tripo (Fase 5).
  - **Padrão visual do jogo inteiro** (aprovado pelo designer; regras no GDD > Lobby 1 > "Padrão de beleza"): técnica
    do vídeo "Environmental Art" (BONES) + pedra lavrada irregular feita por código. Vale para torres e tudo o que vier.
  - Pacote do vídeo (terceiros; arquivos em `lobby1-claude-code/modelos/pacote-bones/`, fora do git): assets
    `108463496741041` (rochas Stone_1–5, plantas, árvores, cercas → `ServerStorage.BonesStylizedPackAssets`) e
    `73133614571227` (materiais PBR → `MaterialService.BonesStylizedPBR2`). Overrides: Rock = Ground_06, Basalt =
    Lobby1_Basalto, Ground = Lobby1_Terra, Mud = Ground, Grass = Grass, LeafyGrass = Grass2 (globais: valem também
    nas torres). As MeshParts "Plant" vêm SEM textura: o atlas é `TextureID = rbxassetid://17750471621`.
  - Pedra lavrada: `scripts/lobby1-pedras.py` (GLB: fustes, faixas, capitéis, ábacos, arcos, escada e plataforma do
    altar; asset `76512463950762`) + `scripts/lobby1-pedras.luau` (monta). O importador GIRA a malha 180° em Y
    (o centro z volta com o sinal trocado): cada peça leva `CFrame.Angles(0, π, 0)`. Malha nova = nova versão do
    MESMO asset (`PATCH /assets/v1/assets/{id}` com o arquivo) e apagar o cache `ServerStorage.Lobby1Modelos.Pedras`.
  - Ordem dos scripts do mundo: `lobby1-terreno` → `lobby1-formacoes` → `lobby1-pedras` → `lobby1-cristais` →
    `lobby1-entradas` (escava o Terrain: túnel da Fenda e corredor do Vigia; rodar de novo depois do terreno) →
    `lobby1-tripo-mercado` (Loja do Tanu e Forja de Cristal do Tripo, assets `117044231943259` e `88131421963908`;
    escondem o balcão e a bigorna do LobbyService) → `lobby1-revestimento` (rochas e plantas do pacote; acha paredes
    por raio e evita qualquer peça montada).
    v122 = passe visual; v129 = Coração do Abismo; v133 = entradas das torres (Vigia sem rosto);
    v139 = Observador do Tripo.
  - **Peças no Blender** (`scripts/blender/`, rodam DENTRO do Blender pelo MCP): `lobby1_blender.py` (coordenadas do
    Roblox ↔ Blender, UV plano a cada 8 studs, `roughen` = rocha orgânica, booleano, junção, decimação, exportação
    GLB que devolve o centro de cada malha), `entradas.py` (a Fenda da Torre 1) e `vigia.py` (Portal do Vigia do Sol
    e Estelas Solares; o nicho oval fica vazio). Os geradores em Python puro (`lobby1-pedras.py`,
    `lobby1-cristais.py`, `lobby1-formacoes.py`) são importados lá dentro (bloco lascado, cristal em 3 tons, pedra).
    Asset das entradas: `125244967030800`. Rocha feita de anéis paralelos sem `roughen` parece bolo em camadas.
    Booleano com cortador de várias caixas que se cruzam precisa de `use_self` (sem ele o EXACT devolve lixo) e a
    redução (`decimate`) vem DEPOIS dos booleanos. Relevo fino (rosto) com o material Rock some sob a textura.
    Rosto e caveira no nicho foram testados e descartados pelo designer: não propor de novo sem ele pedir.
  - Cristais (`scripts/lobby1-cristais.py` + `.luau`, asset `120692311991767`): Coração do Abismo, Anéis Rúnicos e
    Feixe Ascendente. Cristal estilizado em 3 malhas por TOM de face (claras e médias Neon, escuras SmoothPlastic):
    Neon puro apaga as faces (borrão rosa), cor clara de Neon estoura em branco com o Bloom e Glass fica preto à
    noite. Malha "aberta" (só uma parte das faces) leva `"open": True` no .py (pula a checagem de volume).
  - **Modelos do Tripo (plano pago do Filipe):** ele gera, exporta e importa pelo Importador 3D do Studio (sobe malha
    e textura como assets da conta; o modelo cai no Workspace com 1 m = 3,57 studs e SEM âncora). Eu monto o modelo
    final por script a partir dos ids (`AssetService:CreateMeshPartAsync` + `SurfaceAppearance.ColorMap`), apago as
    cópias soltas do Workspace e o jogo clona o modelo. Textura chega em 1024 (limite do Roblox: 2K não ganha nada).
    Primeiro: o Observador (`scripts/lobby1-observador.luau` → `ServerStorage.Lobby1Modelos.Observador`, 7,6 studs,
    "Head" invisível no capuz para a câmera da conversa e o "!"; o NpcService usa o greybox se o modelo faltar).
  - **Guia de Designer** (`docs/Guia de Designer — Lobby 1.md`, 27/11): quando discorda de um documento antigo, vale o
    guia. Seção 9 = texturas.
  - **Texturas próprias dos personagens** (a do Tripo não é usada): `scripts/blender/texturas.py` importa a malha (o
    Tripo entregou TODAS com esqueleto), põe na altura, abre UV nova, ASSA os dados no Cycles (posição, zona, ruído, AO
    perto/longe, bordas pelo Bevel; o mapa normal sai pronto) e COMPÕE os mapas em numpy (mudar cor não precisa assar
    de novo). PNGs sobem como Decal pelo Open Cloud; o id da IMAGEM sai do `InsertService:LoadAsset(decal)` (Decal.Texture).
    No Roblox o brilho = (luz + máscara × força × tint) × ColorMap: a cor do brilho vem da ColorMap, tint branco.
    Medido: EmissiveStrength 3 estourava a lava em amarelo-branco (1,2 = laranja); basalto com os hex do guia virava
    mancha preta na luz do lobby (um degrau mais claro). Textura nova demora alguns segundos para carregar: captura
    logo depois da troca mostra a malha branca.
    Retoque sem mexer na malha (mesma UV no Roblox: só sobem os PNGs novos): `T.dados_da_memoria(chave)` relê os
    dados assados que ficam no Blender aberto; regra de zonas mudou → `T.marcar_zonas` + `T.assar_dados(..., so_zonas=True)`.
    Rostos e detalhes da arte (`lobby1-claude-code/Tripo/NPC's/*.png`) são pintados pela POSIÇÃO (frações da altura,
    medidas na malha ou numa vista ortográfica de frente): borda seca entre zonas onde há poucos texels (testa) sai em
    degraus; misture duas composições com uma máscara suave. A `look` do MCP do Blender com alvo sem tamanho (Empty)
    corta a cena: use uma câmera própria (`TX_Camera`) e `mode="camera"`.
  - **Mobs com modelo** (Lasca-Viva, Torre 1): `MobDef.model` = nome em `ServerStorage.PersonagensModelos`;
    `EnemyFactory.dress` (o mesmo dos chefões) veste a caixa e o `client/Controllers/MobVisualController` anima os
    ossos pelos Attributes `Visual`, aviso (`Keys.BossVisual.Telegraph`), `Investida` e `Tonto`. Ponto fraco nas
    costas: Attribute `CostasFrageis` (CombatService). Testar sem a torre: `"SpawnMob"(player, "LascaViva", 22)`.
  - **Equipamentos no corpo** (08/12; encaixe universal em 12/12; GDD > "Aparência das peças" e "Encaixe universal"):
    `scripts/blender/equipamentos.py` modela as peças (mesmas peças e acabamento dos ícones; sem argumentos = prévias
    PNG, `-- --glb` = uma malha por PAPEL de cada forma) → asset `74872521249804` → `scripts/equipamentos-modelos.luau`
    (rodar no Edit; só grava se o `EquipmentValidator` aprovar) → `ServerStorage.EquipamentosModelos/<Forma>_<Marca>/
    <Categoria>_<Lado>` (ex.: `Luvas_Osso/Luva_D`: Model já vestido, Handle invisível no ponto de encaixe com o
    Attachment `RPG_*`, malhas presas por WeldConstraint, Attribute `Medida` = medida do corpo na escala 1).
    **A peça se adapta ao avatar:** `shared/GearFit` (categorias, nomes `RPG_*`, regra do ponto e da medida, limites de
    escala); `server/Equipment/AvatarCompatibility` (lê as juntas em repouso, AnimationConstraint com Motor6D de plano
    B; cria os `RPG_*` na peça do corpo SEM mexer no rig; veredito ok / ajustado / incompatível); `EquipmentFitting`
    (clona, pinta, `Model:ScaleTo`, solda pelos dois Attachments como o `AddAccessory`; NÃO é Accessory de propósito);
    `EquipmentValidator` (confere o cache quando o servidor sobe: peça com erro não é usada, `[Equip]` no console).
    O `GearVisualService` veste (`dress(character, ...)` serve também para bonecos de teste), esconde a mão e os
    acessórios presos nela (transparência original no Attribute `EquipEscondido`, volta quando a peça sai) e refaz
    quando o corpo muda. Peça que não cabe não aparece: `Keys.gearOutOfBodyAttr(slot)` no jogador, o painel avisa.
    `shared/GearVisuals` = só as cores (repete o THEMES do .py). Avatar de referência (escala 1) = o do designer.
    Testar: `"GiveGear"` + `"Equip"`, contar `EquipamentoVisual` no personagem e ler o Attribute `EncaixeVeredito`
    (JSON) dele; `BodyWidthScale`/`BodyDepthScale` do Humanoid simulam outro corpo (o encaixe se refaz sozinho; volte
    para 1 no fim). v285 = cache no padrão do encaixe universal (antes dela, o validador reprova o cache antigo).
    **Bancada de corpos** (`server/Equipment/GearBench`, só no Studio): `"GearBench"(player, defId?, raridade?)` monta
    12 bonecos em fila à frente do jogador (`workspace.DevBench`: o corpo dele, 3 escalas e 8 pacotes do catálogo) e
    veste a peça; `"GearBenchPlay"("walk" | "run" | "dance" | ... | "stop")` anima todos; `"GearBenchReport"()` = JSON
    por boneco (erro do ponto, giro, veredito, mãos e acessórios escondidos). O Animator deixa a última pose no
    `Transform` das juntas: meça o repouso depois do `"stop"` (ele zera), senão aparece um "giro" falso. O `"stop"`
    zera só no servidor (o `Transform` não replica): para FOTOS, zere também no cliente pelo `execute_luau`.
    `forma` (3º argumento de `"GearBench"`/`"GearBenchDress"`) veste outra forma do `GearFit.shapes` (variações em
    teste) sem mexer no catálogo; o validador confere toda pasta de forma conhecida que existir no cache.
    **Botas (12/12, Fase 5):** duas peças por pé, modeladas JÁ VESTIDAS no .py (pé direito do avatar de referência,
    origem no tornozelo, frente = +Y do Blender; a esquerda é espelhada): `Bota` (substitui o pé, presa no tornozelo)
    e `Cano` (em volta da canela, no eixo dela na altura do tornozelo). Escala POR EIXO (`Medida` = Vector3;
    `GearFit.perAxis`; `EquipmentFitting` estica cada malha a partir do Handle): a bota segue largura da canela,
    altura tornozelo-sola (a sola fica no chão) e comprimento do pé; o cano segue largura, grossura e profundidade da
    canela. Cano oval em superelipse (expoente 4): com elipse, as quinas da canela "quadrada" furavam o cano.
    Malhas vestidas no GLB: `<Forma>_<Marca>_<Categoria>_<Lado>_<papel>` (o `equipamentos-modelos.luau` só põe Handle
    e Medida). No Edit, o `require` em cache faz o validador clonado usar o GearFit VELHO depois de mudar categorias:
    monte o cache e confira pelo console do Play (`[Equip]`), que roda os módulos novos.
    Formas finais (escolhidas em 12/12): `BotasCombatente` e `BotasGuardiao` (limites do pé 0,35–2,0, duros
    0,25–2,2). As variações recusadas ficaram no commit `bad181b`. v297 = botas finais.
    **Depois, ainda em 12/12, o designer decidiu que SÓ A ARMA aparece no corpo:** as Botas perderam o `model` no
    Balance/Gear (o código e o cache delas ficaram, sem uso) e o resto da Fase 5 (capacete, peitoral, calças) foi
    abandonado. Foco: tamanho, ângulo e desenho novos das armas, a partir de referências novas.
    **Armas novas (12/12, direção "manopla mágica" + "soco grosso" da folha de referências):** o punho fica SEMPRE
    fechado (pedido do designer: ajuda as animações de golpe). As duas armas = peça `Luva` (punho fechado que substitui a
    mão, presa no pulso) + peça `Bracal` (no antebraço, âncora `EixoDaJuntaDeBaixo` e medida por eixo como o cano da
    bota: fica com o antebraço quando o pulso dobra). Modeladas JÁ VESTIDAS no .py (mão direita, origem no pulso; o
    caminho antigo das malhas "aprovadas em 08/12" saiu do `equipamentos-modelos.luau`). **Escolhidas pelo designer
    (12/12, no avatar):** Luvas = manopla rúnica (barra de espinhos nos nós, pedra no dorso, braçal em sino com
    espinhos), Soco = soco de anéis (punho enfaixado, um anel por dedo, barra com tachas). As variações recusadas ficaram
    no commit `5934f45`. Comparar formas no avatar do jogador: `"GearLineup"(player, { formas }, defId?, raridade?)`
    (uma cópia do avatar por forma, em fila). Asset `74872521249804` revisão 6 (bancada de 12 corpos: ok em todos; 2
    "ajustado" pelo limite de escala). v303 = armas finais no cache.
    **Animações de golpe do Lutador (12/12):** `scripts/animacoes-lutador.py` (Python puro) monta cada golpe como
    KeyframeSequence em `.rbxmx` (`lobby1-claude-code/modelos/animacoes/`) → Open Cloud com `assetType "Animation"`
    (POST cria; nova versão = PATCH no mesmo asset) → ids em `client/Controllers/AttackAnimationController`, que o
    InputController chama junto com o pedido ao servidor (combo de 3, Palma, Chute, Foco, Rajada). "Guarda" (Action,
    em laço) fica por baixo enquanto o combo está aberto; os golpes (Action2) começam e terminam nela. Pose = Transform
    da junta em graus (`CFrame.Angles`); as poses que só seguram a hierarquia vão com Weight 0. Conferir o que subiu:
    `KeyframeSequenceProvider:GetKeyframeSequenceAsync("rbxassetid://id")` no Edit, MAS ele guarda em cache a 1ª
    versão lida na sessão (e `Destroy` na cópia esvazia o cache: a 2ª leitura volta com 0 quadros); a versão nova se
    confere no Play pelo `track.Length`. Gravar para avaliar: câmera presa de LADO (de frente o soco esticado não se
    lê), `video_capture` + clique/teclas reais e folha de quadros com OpenCV (o vídeo sai a 15-30 quadros/s).
    **Versão 2 "anime" + efeitos (12/12, pedido do designer: "ondas de soco saindo, bem chamativo", sem pacote pago):**
    golpes de corpo inteiro (raiz e pernas: passo, agachada, ponta dos pés; a Guarda segue só do tronco para cima) e
    marcadores `KeyframeMarker` no .rbxmx ("Impacto" = "<E|D>:<leve|pesado|final|rajada>", "giro", "foco"; "Carga").
    **v3 (13/12, "bem ruim comparado aos demais personagens"):** guarda mais baixa (na v2 os punhos ficavam do lado do
    rosto e as manoplas cobriam a cara), porte `PorteLutador` (Idle, punhos prontos na frente do quadril) e os efeitos
    no `client/Controllers/FighterFxController`, no estilo das classes novas (anéis entalhados, estrela, raios, esfera,
    corte vertical no uppercut, sino na Palma, cortes no Chute, círculo rúnico no Foco, fumaça, impact frame); o
    `AttackFxController` ficou só com o `kit` usado pelos dois controllers. Vídeos em `build/videos-vfx/v9/`. Medido: o
    script `Animate` padrão para e DESTRÓI toda faixa que já toca quando começa (~0,3 s depois do respawn): o porte
    tocado no carregamento morria sem aviso (o `AttackAnimationController` religa o porte a cada 0,5 s se parar).
    **v4 (14/12, "melhore as animações do lutador"):** as poses saem de PONTOS do punho, não de ângulos à mão: `reach`
    (IK do ombro e do cotovelo por busca) e `strike` (soco de braço esticado mirando um ponto além do alvo). Medido no
    avatar de referência: a manopla (~1,45 stud) é maior que a cabeça e o queixo fica em y ≈ 0,95 (espaço da raiz):
    punho na altura do queixo tapa o rosto inteiro de frente, então a guarda deixa os punhos na frente do peito
    (`LEAD`/`REAR`). O porte só dobra o cotovelo (o ombro segue o andar padrão). Prévia sem subir nada:
    `python scripts/animacoes-lutador.py --json SAIDA.json [nomes]` e, no cliente do Play,
    `KeyframeSequenceProvider:RegisterKeyframeSequence` (funciona no Play; devolve um id temporário) em cópias locais do
    personagem, congeladas num tempo (`AdjustSpeed(0)` + `TimePosition`). O HTTP local é bloqueado pela lista do
    Assistente: o JSON vai colado no código (compacte os números).
    **Animações e efeitos das 4 classes FECHADOS em 14/12** (designer: "finalizamos então as animações e as classes.
    Muito bom."): Lutador v4 + ult de punhos gigantes, Guerreiro, Mago e Arqueiro sem giro. Mexer de novo só se ele
    pedir.
    **Ult = 6 punhos gigantes (14/12, pedido do designer: "atravessar o alvo de várias direções", fumaça e partículas,
    SEM raios):**
    - Marcadores `Gigante` = "1".."6" na Rajada (asset `101337404889752` rev. 5), nos socos de 0,1 a 1,1 s. Cada punho
      chega 0,1 s depois, nos golpes 2 a 7 do servidor; o 8º é a Palma do fim (`barrageFinale`). Nada mudou no balanço.
    - O `FighterFxController` acha o alvo no cliente (mob mais perto com `MobId` na caixa da `HundredFists`) e faz cada
      punho vir de uma direção (`GIANT_FROM_DIRS`, no espaço do Lutador). Cada punho: chega acelerando de 16 studs,
      para 0,05 s, sai 9 studs do outro lado e some.
    - Malha `Anime_Punho*` (asset `87819124324262` rev. 5): 3 tons de face e a casca. Não usa raio nem partícula
      "eletrico".
    - Vídeos: `build/videos-vfx/v11/` (`rajada-6-punhos.mp4`; `lutador-v4-golpes.mp4` = combo, Palma, Chute e Foco
      da v4). Place v387.
    Texto abaixo = v2 (a lógica dos marcadores, cores e sons continua; o que era do AttackFxController agora é do
    FighterFxController).
    O `client/Controllers/AttackFxController` escuta o `AnimationPlayed` do Animator de CADA jogador e liga o
    `GetMarkerReachedSignal`: anéis de choque saindo do punho, estrela de impacto, riscos, onda no chão com poeira,
    punhos fantasmas (Rajada), rastros, carga; no próprio jogador, nos pesados, FOV, linhas na tela e hitstop. Cores
    (`PALETTES` no controller): uma dominante e uma de destaque por golpe (azul, rosa, amarelo, branco; a Rajada passa
    por todas, soco a soco); mudar a cor de um emissor muda as partículas que já saíram dele, então cada cor tem o seu
    emissor. Marcador no tempo 0 pode não disparar (a Carga da Palma
    fica num quadro em 0,02 s). Texturas brancas de `scripts/golpes-texturas.py`, subidas com `assetType "Image"` (o
    id serve direto em Texture; "Decal" não serve) e pré-carregadas (sem isso, as primeiras partículas saem como
    quadrados brancos; imagem recém-subida leva vários minutos em "content representation is being generated").
    Medido: com o Studio em rotação "relativa à câmera" (`UserGameSettings.RotationType = CameraRelative`), a câmera
    presa faz o personagem virar para onde ela olha (no mesmo teste ele também andou ~9 studs sozinho, causa não
    confirmada): para gravar, force `MovementRelative` no mesmo
    `RenderStepped` da câmera, ancore o `HumanoidRootPart` só no cliente e devolva tudo no fim.
    **Soco que acerta = biblioteca Pro Sound Effects (12/12, v3):** depois de duas versões nossas reprovadas, o
    `client/AttackSounds` toca gravações reais da conta "ProSoundEffects" da Creator Store (o Roblox licenciou para
    qualquer experiência; ids 9117…/9120…, "Courtesy of Pro Sound Effects" na descrição; não gasta upload): "Punching
    Bag Hits" (leve e Rajada) e "Punch Kit Beefy Hit" (pesado), cada versão com o seu volume. Na busca da loja quase
    tudo de "punch" é upload de usuário copiado de jogo ou de biblioteca paga (Hollywood Edge, Minecraft): não usar. Os
    "Whoosh Heavy Punches" de lá são sopro grave (98% abaixo de 150 Hz: mudos no celular); o "vuuush" continua o nosso.
    Medir asset do Roblox sem baixar: no Edit, AudioPlayer -> Wire -> AudioAnalyzer (toca mudo, sem saída) e
    `GetSpectrum()` (512 faixas de 0 a 24 kHz) a cada quadro; volume percebido = máximo de √Σ(faixa × peso A)². Bateu
    com a medida em Python (−2,8 contra −2,9 dB). O OpenGameArt recusa leitura automática (403): não contornar.
    **Sons dos golpes (12/12; primeiro som do jogo):** montados por `scripts/golpes-sons.py` (numpy + PyAV; filtros
    escritos à mão; `--previas DIR` grava cada tomada e `sequencia.wav`, os golpes no tempo e no volume do jogo, para o
    designer OUVIR ANTES de subir) num arquivo só, `GolpesSons.wav` (asset `75049413506037`, v2); o `client/AttackSounds`
    toca cada som como um trecho (`AudioPlayer.PlaybackRegion`), sorteando a tomada sem repetir a anterior, com 12 vozes
    já carregadas (AudioPlayer -> Wire -> AudioEmitter num Attachment da âncora dos efeitos) e o AttackFxController chama
    nos mesmos marcadores. **A v1 toda sintetizada foi reprovada ("parecia bateria virtual"):** corpo de soco feito de
    senoide que cai de tom = bumbo eletrônico. A v2 usa gravações CC0 do Kenney (`sons-cc0/`, com as licenças: soco,
    pancada, pedras, pano) em camadas; só o par do Foco Interior (aprovado) continua sintetizado, em `sons-aprovados/`.
    Volumes: o script mede o volume percebido (ponderação A) e calcula o do jogo por alvos em dB comparados ao FocoBurst
    (`LEVELS`). O pico de golpe grave é o GRAVE (quase não conta para o ouvido): compressor com ataque lento piorou e
    limitador não mudou nada; o que adiantou foi cortar abaixo de 70 Hz e −4 dB abaixo de 150 (corte pela FFT com folga:
    sem ela, e com camadas cortadas secas, estalava). **Áudio no Open Cloud não aceita versão nova e o upload tem limite**
    (100 por mês com identidade verificada, 10 sem): som novo = gerar o arquivo inteiro, subir de novo e trocar o id e a
    tabela (o script imprime). Ruído branco deixa o "vuuush" chiado (centro em ~8 kHz): use o rosa e filtros em série.
    Meça o equilíbrio com a ponderação A: o grave quase não se ouve no celular, então o "pá" de 0,6 a 2,5 kHz manda.
    Recém-subido, o áudio fica em moderação ("Reviewing"), mas já toca no Studio para o dono. Ouvinte = câmera
    (`SoundService.DefaultListenerLocation = Camera`, no place). Conferir sem ouvir: um `AudioAnalyzer` ligado por Wire
    ao `AudioListener` da câmera (no cliente) e ler `PeakLevel`/`RmsLevel` durante os golpes.
    **Conferido com 2 clientes (12/12):** a animação do Jogador 1 chega ao Animator do Jogador 2, os marcadores disparam
    lá e os efeitos e sons saem no cliente dele. Receita: Jogador 1 preso (`Anchored` no cliente dele) olhando para
    oeste em (−6, y, 80); Jogador 2 em (−6, y, 66) com a câmera presa de lado; registros e `video_capture` na janela do
    Jogador 2; clique e teclas na do Jogador 1. No Server & Clients, a 1ª tentativa subiu só o servidor (nenhum
    cliente entrou em 60 s): fechar e abrir de novo resolveu. v315 = golpes com cores por golpe e sons; v317 = soco com gravações da Pro Sound Effects (aprovado).
  - **Fornax (etapa 4):** o BossService escala o modelo vestido para `modelHeight` (Attribute `Escala` no modelo; o
    cliente escala a subida e descida das poses). Fases, ultimate, janela exposta e sono são dados do BossDef
    (`phases`, `ultimate`, `exposed`, `sleeps`, `comboFromPhase`); Attributes do modelo: `Dormindo`, `Exposto`,
    `Fase`, `DanoRecebido` (o CombatService multiplica o dano por ele). Plataformas da arena: `built.arenaPlatforms`.
    Fúria (fase 3): o BossService troca a SurfaceAppearance de cada peça pela variante
    `ChefoesModelos.<id>.Variantes.Furia_<peça>` (`furyColor` no `scripts/chefoes-modelos.luau`). Vitória: o
    `TrophyService` (Balance/Trophies) solta a Picareta onde ele caiu (8 s para pegar; teste com o personagem já perto,
    na MESMA chamada que mata o chefão) e manda a legenda (Remote `Narration`, Story/Dialogues `Narration_...`).
    `"SetTrophy"(player, "Picareta", true)` mostra a Picareta no pedestal do lobby (na frente do Marco dos Recordes).
    Testar a luta: baixar `boss.Humanoid.Health` para 64% / 30% dispara as ultimates (cada uma ~16 s até a fase
    seguinte); deixe o personagem numa plataforma e cure num laço (`_G`), senão ele morre entre as chamadas e o andar
    recomeça (gasta vidas).
  - **Chefões do Tripo** (`lobby1-claude-code/Tripo/Bosses/`): `scripts/blender/chefoes_tripo.py` limpa (o Golem veio
    com um golem pequeno, pedestal, placas e cacos voando: sai por pedaço solto da malha), põe na escala e exporta;
    `scripts/chefoes-modelos.luau` monta `ServerStorage.ChefoesModelos.<bossId>` (assets `106231545121719` Golem e
    `119906539899630` Kokuryū). O BossService veste o corpo do código (caixa invisível = colisão e alvo) com o modelo:
    cada peça presa por Motor6D na peça "Pai" dela, girando na "Junta" (Attributes do modelo). O
    `client/Controllers/BossVisualController` anima: o Golem tem **esqueleto Mixamo do Tripo** (`GolemRig.glb`, asset
    `93271892979410`, `chefoes_tripo.preparar_golem_rig`; o Open Cloud aceita GLB com esqueleto: a MeshPart chega com
    os Bones dentro) e o controller gira os ossos (`BONE_MAP`: giro no espaço do chefão -> repouso⁻¹ * giro * repouso)
    com poses por golpe (o servidor manda o id no Attribute `TelegraphAttack`). O **Kokuryū** também tem esqueleto
    (rig "Outro" do Tripo, `KokuryuRig.glb`, asset `96991300145861`, `chefoes_tripo.preparar_kokuryu_rig`: a cauda
    veio fundida no corpo onde se cruza; o conserto tirou o osso solto do nó e faz o laço e a ponta só mexerem longe
    dele) com poses de serpente (`serpentPose`; o "subir/descer a cabeça" gira em volta do eixo do pescoço medido no
    repouso). Reservas que o jogo não usa: `TowerGuardian_Pedacos` (Golem em pedaços, Motor6D) e `Geomancer_Inteiro`
    (Kokuryū de uma peça). Testar com o pescoço/cauda em pose no Blender antes de exportar: rig do Tripo pode vir
    errado onde a malha se cruza. O importador de glTF do Blender cria uma "Esfera icosaédrica" para desenhar
    os ossos: não confundir com a malha (pegue a malha filha do esqueleto, com grupos de vértices). Malha do Tripo vem como
    triângulos soltos: soldar as costuras (`remove_doubles`) antes de separar por pedaço. Gravar a luta para avaliar:
    `video_capture` + folha de contato com OpenCV (`cv2`, instalado); tire os mobs do andar e esconda as paredes da
    arena só no cliente (`LocalTransparencyModifier`), senão a câmera fica atrás delas.
  - **Arquivo Soterrado** (fase 6, 29/11; `scripts/lobby1-arquivo.py` -> asset `91827708659863` ->
    `scripts/lobby1-arquivo.luau`, que monta `Workspace/Lobby1/Roleplay/Arquivo Soterrado` e refaz tudo menos a pasta
    `Enchimento`): Estante dos Poceiros (8 nichos, Attachments `Nicho_n`), estantes de pedra, mesas com bancos (Seats),
    trecho do Piso de Áuren e 4 Lanternas de Áuren (Attribute `Lanterna`). O `RoleplayService` põe as Tábuas nos
    nichos (cada jogador só vê as suas: `client/Controllers/ShowcaseController`) e acende/apaga as lanternas. Enchimento
    pequeno (livros, pergaminhos, velas) vem da Poly Pizza pelo MCP do Blender (precisa da chave de API do Filipe no
    addon): cada modelo separado por papel (capa, páginas, cera, chama...) num GLB só (asset `133448412995619`) e
    recolorido no Roblox por `scripts/lobby1-arquivo-enchimento.luau` (refaz só a pasta `Enchimento`; rodar DEPOIS do
    `lobby1-arquivo`). v217 = Arquivo com enchimento. Prompt fora da tela não aparece: com a câmera presa em outro
    lugar, o E não aciona nada. Sem grama no chão do Arquivo: a "grama" das touceiras é a decoração do Terrain sobre
    Grass/LeafyGrass (o `lobby1-terreno` zera o musgo ali; o `lobby1-revestimento` livra só as áreas de `CLEAR_AREAS`,
    sem contar caixas de blockout: a das Galerias Altas cobre o lobby quase inteiro). `ONLY_PLANTS` no revestimento
    refaz só as plantas.
  - **Acampamento dos Exploradores** (fase 6, 29/11; `scripts/blender/acampamento.py` -> asset `130726490818840` ->
    `scripts/lobby1-acampamento.luau`, que refaz `Workspace/Lobby1/Roleplay/Acampamento dos Exploradores` inteira):
    fogueira (Attribute `Lanterna` + `NomeLuz`: o `RoleplayService` acende/apaga; fogo de PARTÍCULAS num Attachment
    `Fogo` (chamas, miolo, fumaça e brasas com as texturas `rbxasset://textures/particles/fire_main.dds`/`smoke_main`/
    `sparkles_main`; a chama de malha Neon parecia um cone de plástico e o designer reprovou); a luz tem a tag
    `Tremula`: o `client/Controllers/FlameController` faz oscilar. Attachment sem pai: `WorldPosition` vira posição
    local; ponha o `Parent` ANTES), 2 troncos e 2 pedras
    com Seats, 4 tendas nos lugares do blockout (Seat na entrada; a lona não colide, duas `Parede` invisíveis fecham
    os lados), mesa de mapas, Quadro de Avisos (Attribute `QuadroDeAvisos`: o prompt "Ler" abre a janela do
    `client/Controllers/NoticeBoardController`, textos fixos em `Story/Notices`) e enchimento da Poly Pizza no mesmo GLB.
    Brasa Neon: cor funda (laranja claro estoura em amarelo com o Bloom). Malha antiga com o mesmo nome no Blender
    fazia o GLB sair com "Nome.001": o `export_glb` agora tira o nome dela. Rótulos dos lugares (BillboardGui
    `Rotulo`) ficam numa Part-âncora "Rotulo" (o do Arquivo se perdeu na 1ª montagem e foi refeito). v221 = Acampamento;
    v222 = fogo de partículas.
  - **Lago Espelhado** (fase 6, 29/11): o Terrain do lago (contorno orgânico, prainha de areia, 2 ilhotas, poço fundo
    no pé da queda e a BOCA em arco da Cascata do Abismo no paredão da saliência norte, borda em y = 24) sai do
    `lobby1-terreno` com `ONLY_LAKE = true` (reescreve só `LAKE_BOX`). **Medido: gravar Water com ocupação parcial
    numa célula que já é sólida NÃO muda nada** (o script limpa a região com ar antes; o raycast e o ReadVoxels no Edit
    logo depois mostravam o lago velho). Depois, `scripts/lobby1-lago.luau` monta `Workspace/Lobby1/Roleplay/Lago
    Espelhado` (peças de `scripts/blender/lago.py` -> asset `92269587520613`: drusas, BrotoLume, CogumeloLume, Poço de
    Calor): cascata de Beams em camadas (textura própria do `scripts/lobby1-lago-texturas.py`, Decals
    `104989874904039`/`82532374639428`/`74170586838442`; ids de imagem no script), espuma, gotas, névoa, borrifos,
    anéis, filete lateral; drusas e 3 luzes no fundo; assentos (pedra e tronco do Acampamento); vaga-lumes; Poço de
    Calor de CrackedLava (Neon liso parecia plástico) com bolhas, vapor e luz que treme. A água (cor, transparência,
    reflexo, ondas) é do `client/LightingPresets` (`water`): o lobby tem a do lago e as torres a de antes. v227 = Lago.
  - **Galerias Altas** (fase 6, 29/11; `scripts/blender/galerias.py` -> asset `85407186064825` ->
    `scripts/lobby1-galerias.luau`, que refaz `Workspace/Lobby1/Roleplay/Galerias Altas`): 10 casas de pedra lavrada
    nos lugares do blockout (4 inteiras com interior: cama, mesa, banquinhos com Seat, lanterna que acende; 6 em
    ruína), as casas 2 e 6 (com o rótulo) numa plataforma com escada; a porta vira um Model "Porta" com o pivô na
    dobradiça e o Attribute `Porta` (o `RoleplayService.setupDoor` abre e fecha para todos com tween). Malha com vãos
    (casa com porta): `CollisionFidelity = PreciseConvexDecomposition` (dá para mudar pelo `execute_luau` no Edit; com o
    padrão a porta podia fechar). Ponte de corda (x de -82 a 82, z -260) com piso e grade invisíveis seguindo a
    barriga; escada com rampa invisível; 6 Braseiros de Áuren (os 2 provisórios da pasta Luzes saíram) com o fogo de
    partículas da fogueira; 4 mirantes com banco. v230 = Galerias.
  - **Túnel dos Ecos** (fase 6, 29/11; `scripts/blender/tunel.py` -> asset `87750414193767` -> `scripts/lobby1-tunel.luau`,
    que escava o Terrain e refaz `Workspace/Lobby1/Roleplay/Túnel dos Ecos`): passagem secreta de 439 studs da gruta
    atrás da Cascata do Abismo (3 pedras de pisar na margem oeste, sob a saliência) até o paredão atrás da Estante dos
    Poceiros, contornando por trás a reentrância do altar (rocha maciça a partir de z = -312; a caverna acaba em -344).
    O Terrain sai da função de distância do `PATH` (chão, meia-largura e altura por ponto) e NÃO mexe em células de água;
    rodar de novo DEPOIS do `lobby1-terreno` (que apagaria o túnel); `ONLY_PIECES = true` refaz só as peças. As peças
    acham as paredes pela mesma função (sem raycast). Saída: `EstanteQueGira` (porta do `RoleplayService` com
    `NomePorta`/`TextoAbrir`/`FechaSozinha` = 15 s, só fecha sem ninguém a 9 studs; abre girando +90° para dentro do
    túnel). Parede dos Nomes: placa invisível com a tag/Attribute `Inscricao` (`Story/Inscriptions`; o
    `client/Controllers/InscriptionController` escreve na pedra e abre a janela). Cristais que acendem: Drusas do Lago com
    a tag `CristalEco` (`client/Controllers/EchoCrystalController`; Model `Atomic`: com o streaming o Model chegava antes
    das peças e nada acendia). Perto das paredes o Terrain real faz uma rampa que a
    função de distância não vê: o passo final do script assenta cristais, musgo, poças e trilhos por raio (rode uma vez
    inteiro e outra com `ONLY_PIECES`, já com o Terrain assentado). v234 = Túnel (antes do assentamento).
  - **Piso de Áuren** = `Workspace/Lobby1/Nave/Avenida das Colunas`, um Model só com as 47 `Laje` (as colunas ficam
    em `Colunas do Salão`). Topo das lajes em y ≈ 0,4 (centro −0,1, apoiadas no chão de −0,6). Em 28/11 o modelo
    apareceu girado ~4,5° pelo pivô (provável giro sem querer no Studio): virou uma rampa de y −2 a 10 na avenida.
    Corrigido na v170. Conferir com um perfil de raios (`Raycast` de cima a cada 8 studs) quando o piso parecer torto.
  - Capturas de áreas ainda sem luz (Fase 6): clareie `Lighting.Ambient`/`ExposureCompensation` só para a foto e
    devolva os valores do `LightingPresets.Lobby1` (no Edit o Lighting do place espelha o preset).
- Câmera no Play (datamodel `Client`): o próprio `execute_luau` devolve o `CameraType` ao valor de antes quando a
  chamada termina (console: "The execute_luau changed camera type. Resetting..."). Para fotografar um ponto, prenda a
  câmera num `RenderStepped` guardado em `_G` (desconecte o anterior antes de prender outro) e capture enquanto ele roda.
- **Celular:** o jogo é só paisagem (`StarterGui.ScreenOrientation = LandscapeSensor`, place v210). Simulador
  (`StudioDeviceSimulatorService`): escolha o aparelho NO MODO EDIT, antes do Play (no Play o setter falha); uma vez o
  place fechou logo depois de ligar o simulador e dar Play (reabrir resolveu); desligue no fim (`StopSimulationAsync`).
  O joystick não aparece no simulador (o Studio também liga teclado e mouse). Medir desempenho: `SceneAnalysisService:
  GetTriangleCompositionAsync()` no datamodel `Client`, câmera presa nas 4 direções (sem contar `Shadows`).
- `screen_capture`: uma por vez (duas em paralelo: uma deu timeout e a outra veio em branco). BillboardGui não aparece
  na captura do modo Edit; no Play, a com `AlwaysOnTop = true` também não (números de dano, o "!" dos NPCs: medido
  07/12). Para fotografar, desligue o `AlwaysOnTop` no cliente pelo `execute_luau` (os números nascem no `PlayerGui`:
  `ChildAdded` guardado em `_G`) e desfaça depois. O `execute_luau` não lê `Lighting.Technology` (falta de capability). Captura toda branca
  (até o céu) com o eixo de orientação mexendo = o Studio parou de desenhar o 3D (aconteceu depois de reescrever o
  Terrain inteiro); um Play + Stop fez voltar. Depois do `WriteVoxels` do Túnel dos Ecos, nem dois Play + Stop
  resolveram (nem no Play): só reabrindo o Studio. Em 30/11 voltou depois de ligar e desligar o simulador de aparelho
  (muda o tamanho da tela): tente isso antes de pedir para reabrir. Em 12/12 (bancada de corpos) apagou duas vezes logo
  depois de levar a câmera presa para ~3 studs de um boneco (uma vez só reabrindo resolveu; na outra, Play + Stop).
  Para fotos de perto, deixe a câmera a ~8 studs e aproxime pelo `FieldOfView` (16 a 22, no mesmo `RenderStepped`):
  assim funcionou em todas. Em 12/12 (armas novas) apagou no Play logo na SEGUNDA posição da câmera presa (a primeira
  saiu boa); ligar e desligar o simulador no Edit resolveu uma vez e, na seguinte, nada resolveu (nem no Edit): tire o
  máximo da primeira foto de cada Play (monte tudo numa cena só). As capturas ficam em disco (`tool-results` da sessão): reaproveite as boas.
  Em 13/12 apagou na 2ª posição da câmera e fechar e abrir o place pelo MCP (`save_place`, `close_place`, `open_place`)
  NÃO resolveu, nem o simulador (`SetDeviceAsync` + `StopSimulationAsync`): só reiniciando o Studio. Testes sem imagem
  continuam valendo (conferir instâncias e Attributes pelo `execute_luau`). Depois de abrir o place, o Rojo pede
  Connect: clique pelo `user_mouse_input` com o `plugin_gui_id` do widget do Rojo (`list_plugin_guis`) no centro do
  botão `NotConnectedPage.Buttons.Connect` (posição lida em `PluginGuiService["Rojo 7.7.1"]`).
  Reabrir o Studio resolveu; depois, com o 3D apagado no Edit (captura com timeout), ligar e desligar o simulador
  resolveu de novo. Captura com um pedaço da tela de UMA cor lisa (roxa, rosa) NÃO é o defeito: é a câmera atrás de uma
  peça (o Marco dos Recordes fica em z ≈ 104, atrás do Círculo Rúnico). Lance raios da câmera até o alvo antes.
- O jogo **ainda não é público**: vai a público quando o Lobby 2 estiver pronto com as duas torres (GDD > Visão geral).
- O place está na nuvem com o nome antigo **"Torres e Labirinto"** (o título agora é "Ascending Labyrinths"; renomear
  no Creator Hub é AÇÃO MANUAL), placeId `91794479071367`, universeId `10776412975`
  (o `save_place` reporta `location: TeamCreate`).
- O `studio_id` muda quando o place é salvo/reaberto: sempre chame `list_roblox_studios` de novo em vez de reutilizar um id antigo.
- Ruído conhecido no console (não é do nosso código): `ContentId: rbxassetid://203785492 failed ... Asset type does
  not match` (modelo Baseplate) e mensagens `[Assistant] ...` (plugin do Assistente do Studio).
- O `rojo serve` 7.7.1 pode travar no Windows ao substituir um arquivo inteiro (`Rojo crashed! ... NotFound ...
  change_processor.rs`). Sintoma: arquivos novos não aparecem no Studio. Solução: reiniciar o `rojo serve` e clicar
  de novo em Rojo > Connect no Studio (o plugin não reconecta sozinho).
- **SEMPRE, no início de todo teste, confira o modo com `list_roblox_studios`.** Se o Studio estiver em Play, pode
  ser o USUÁRIO jogando: não rode nada nessa sessão (um teste já matou o personagem dele e apagou o progresso).
  Peça para ele parar o Play. Além disso, `start_stop_play(true)` com o Studio já em Play não reinicia: o teste
  rodaria o código ANTIGO.
- Antes de dar Play depois de mudar arquivos (inclusive depois do `stylua src`, que reescreve arquivos), confira
  que o Rojo já sincronizou: `execute_luau` no datamodel `Edit` procurando um trecho novo no `.Source` do script.
  Um Play iniciado antes da sincronização roda a versão antiga (aconteceu no M4: HUD "sumido").
  Medido em 08/12: com várias edições seguidas no MESMO arquivo, o Rojo perdeu a última (as anteriores chegaram).
  Regravar o arquivo com o mesmo conteúdo não resolve; mudar algo nele (um comentário) faz sincronizar.
- No datamodel `Edit`, `require` fica em CACHE: depois de mudar um módulo já carregado num teste anterior, o
  `require` devolve a versão VELHA. Para testar a nova: `local c = mod:Clone(); c.Parent = mod.Parent;
  local M = require(c); c:Destroy()`.
- **Fluxo do jogo:** o jogador nasce no LOBBY 1, no Círculo Rúnico (0, 4, 80), olhando para o Altar do Coração (−Z).
  No meio da nave, os portais: `TowerPortal_1` a oeste (−55, 0, 0) e `TowerPortal_2` a leste (55, 0, 0), que pede
  nível 10 + acesso da conta. Loja (191, 0, 144) e Forja (155, 0, 191) na frente dos prédios do Tripo no Mercado das Raízes (sudeste). Para
  testar a torre pelo MCP: levar o personagem até `workspace.Lobby.TowerPortal_1` e
  **esperar ~10 s parado em cima** (espera do grupo; sair do portal cancela) ou usar
  `Players:GetPlayers()[1]:GetAttribute("InRun")` para saber onde ele está. Game over / torre concluída = lobby.
  - **NPCs do lobby** (`workspace.Lobby.Npcs`): o Observador ao pé do altar (−14, 0, −72), Ariadne de costas para a
    rocha da coluna L3, perto do portão da Torre 2 (21,96, −0,45, 11,71; `FACINGS` no NpcService), Tanu na ponta da loja e Brokk na ponta da Forja. Falar = levar o personagem até perto e
    apertar F (`user_keyboard_input`); a conversa avança com Espaço. O prompt mais perto ganha: ao lado do balcão, o
    F abre o NPC, não a loja (medido com Tanu).
    **Pose dos NPCs** (`client/Controllers/NpcVisualController`): gira os ossos Mixamo no cliente (Ariadne: braços
    cruzados + respiração). Os giros foram achados fora do Studio, lendo `modelos/personagens/Ariadne.glb` em Python
    (ossos, pele e prévia) e mirando ombro → cotovelo → pulso → mão; do glTF para o Roblox, x e z trocam de sinal.
  - **Torre 1 = caverna** (`Balance/Towers` > `layout = "Cavernas"`; a Torre 2 é `"Labirinto"`): `CavernGenerator`
    (grade 7 × 7, só dados; `debugMap` imprime o mapa no Output a cada andar) → `CavernBuilder` (greybox) →
    `GrutaService` (acordar, Véu, mobs, placas, Portal). No workspace: `Floor_<n>/Gruta_<i>_<papel>_<tamanho>` (i = 1
    Entrada, depois o caminho em ordem, o Portal por último e os ramos no fim) e `Floor_<n>/Mobs`. Os mobs só nascem
    quando a gruta acorda (`Room` = índice da gruta). As grutas não fecham: o único `VeuDeCristal` fica na penúltima
    gruta do caminho, na boca da Gruta do Portal, e some com 80% dos mobs do andar mortos (Attributes `MobsDefeated` /
    `MobsNeeded` / `GateOpen`). Testar pelo servidor: `PivotTo` para o centro do `Floor` da gruta acorda;
    `Humanoid.Health = 0` nos mobs conta (`Destroy` NÃO conta: o Died não dispara); pisar nas `Puzzle/Plate_*` da Gruta
    do Portal acende o `PortalDaDobra`; ficar nele leva ao próximo andar. O andar 5 é fixo (Antecâmara + arena).
    Cronômetro no console (`[Tempo]`): cada andar (do começo à passagem, wipes incluídos) e o total no fim da run
    (vitória = queda do chefão; também game over e saída). `GoToFloor` conta como andar concluído.
    **Caverna em Terrain** (`Dungeon/CavernTerrain` + `CavernDecor`, números em `Balance/Caverns > terrain/decor`):
    gerada na hora (o Terrain dos testes some ao parar o Play) e apagada por região quando o andar acaba. Não há mais
    `Floor` nas pastas das grutas (o chão é Terrain em y = 50): ache o centro pela célula do mapa do console
    (origem 1000, 50, 0 + célula × 224). NÃO teleporte o personagem para um ponto qualquer da gruta: dentro de um
    rochedo de Terrain ele é empurrado através da casca do chão (a rede de segurança do DungeonService o devolve à
    entrada). Para fotos, tire os mobs com `Destroy` e prenda a câmera (as Gotas da Fenda são a única luz).
    **Ambientes** (`Balance/Caverns > environments`, Attribute `CaveEnvironment` da run; luz em
    `LightingPresets.byEnvironment`): forçar o do próximo andar novo com `"CaveEnvironment"("PocosDeCalor")` antes do
    `"GoToFloor"`. Peças em `ServerStorage.Torre1Modelos.Ambientes` (`scripts/torre1-ambientes.py` → asset
    `136087355879405` → `scripts/torre1-ambientes.luau`); materiais de Terrain só da torre (Sandstone, Salt, Limestone,
    CrackedLava, Asphalt, Pavement: o lobby não usa) com variantes `MaterialService.Torre1` (`scripts/torre1-materiais.luau`)
    e cores no código (`terrainColors`, o servidor aplica). A decoração acha paredes pela função de distância
    (`CavernTerrain.wallHit`), não por raycast. Medido: o chão da gruta fica EXATAMENTE em floorY (50,00) em Play; o
    raycast no Terrain logo depois de escrevê-lo no modo Edit deu 48,9 (errado: peças planas saíram enterradas).
    Peças principais (`Dungeon/CavernPieces`: Portal da Dobra, placas rúnicas, Véu de Cristal, Ponte dos Poceiros) em
    `ServerStorage.Torre1Modelos.Pecas` (`scripts/torre1-pecas.py` → asset `76250478564731` →
    `scripts/torre1-pecas.luau`). Giro e flutuação: tag `Gira` + Attributes `GiraGrausPorSegundo`/`Flutua`/`PivoBase`
    (`client/Controllers/CaveFxController`). Rio de lava: `gruta.river` (CavernDecor.plan), escavado no Terrain e
    checado no laço da lava do DungeonService (quem está na Ponte, acima do chão, não queima).
    **Troca de andar aos poucos:** `DungeonService.startFloor` ESPERA a montagem (Terrain e decoração cedem o thread)
    com os participantes ancorados e o Attribute `FloorLoading` (tela de passagem: `client/Controllers/
    FloorLoadingController`); uma montagem por run; se a run acabar no meio, o andar novo é apagado. Quem chama de
    dentro de um laço (Portal, saída do puzzle) usa `task.spawn`. Nos testes, `"GoToFloor"` só volta quando o andar
    está pronto.
    **Segredos** (`SecretService`; peças em `Dungeon/SecretPieces`; números em `Balance/Caverns > secret`): a Gruta
    Esquecida é uma gruta do andar (role `Segredo`, `S` no mapa do console); a boca oculta fica em
    `gruta.secretMouth` e o conjunto em `built.secret` (a Vereda NÃO é garganta). Testar: `"ForceSecret"("Rachada" |
    "Raiz" | "Cristal" | "Cascata")` antes do `"GoToFloor"` (o próximo andar novo tem segredo), `"Secret"(player)`
    (onde fica), `"OpenSecret"(player)`, `"SetTablets"(player, {1, 2})`. Os golpes acertam a boca pela tag
    `Breakable` (CombatService avisa o SecretService). O wipe de um andar forçado refaz SEM o segredo (a força vale
    uma vez). O prompt do Baú e da Tábua é o E (segurar 0,3 s).
    **Pivô dos modelos guardados da Torre 1** (`Torre1Modelos.Pecas`/`Ambientes`): é o CENTRO da peça principal, não a
    origem do .py (com `PrimaryPart`, o Roblox ignora o `WorldPivot` que os scripts de cache põem). O
    Todo clone desses modelos compensa (`* CFrame.new(pivot.Position * escala) * pivot.Rotation`: `CavernDecor.placeModel`,
    `CavernPieces`, `SecretPieces`, `HazardPieces`), então a ORIGEM do .py (a base) vai para o CFrame pedido. Peça nova
    vinda desses caches: use o mesmo clone, nunca `PivotTo` direto.
    **Perigos dos ambientes** (`HazardService`; peças em `Dungeon/HazardPieces`; números em `Balance/Caverns >
    hazards`): planejados no chão pelo `CavernDecor.plan` (`gruta.hazards`); o canal das Cisternas é um `gruta.river`
    com `kind = "Water"` e a caixa com a tag `Correnteza` (o `client/Controllers/CurrentController` empurra o próprio
    personagem; o servidor só os mobs). Testar: `"Hazards"(player)` (JSON) e `"FireHazard"(player)` (dispara o mais
    perto; o ciclo normal continua: personagem parado na área leva dano entre as chamadas). **`Humanoid:Move` pelo
    `execute_luau` no cliente NÃO anda** (o ControlModule reescreve o Move a cada frame): para medir movimento, segure
    W com `user_keyboard_input` e a câmera presa olhando para onde ele deve ir.
    As poças de lava (Poços de Calor e arena) queimam (5/s, `CombatService.environmentDamage`, checadas no laço da
    rede de segurança); as rachaduras não.
  - **Várias runs por servidor** (`server/Runs/RunRegistry`): cada grupo tem a sua run em `workspace.Runs.Run_<id>`,
    a 2400 studs da anterior (o andar em caverna ocupa até ~1.570). O estado da run (andar, vidas, placas, chefão) fica em Attributes de cada
    participante (`Keys.RunAttr`), não no workspace. Serviços da run recebem a `run` como parâmetro.
- **Salvamento (DataService):** no Studio usa o DataStore `PlayerData_Studio` (separado do jogo publicado,
  `PlayerData`). Precisa de "Enable Studio Access to API Services" ligado (Configurações da Experiência >
  Segurança; já ligado). Sem acesso, o jogo roda "sem salvar" (aviso no HUD) e nunca grava. O personagem de teste
  do Studio agora PERSISTE entre Plays (nível, Gold, atributos). Formato e validação: `server/Data/PlayerSchema`.
  - Formato **v4**: peças de equipamento da conta (`gear`) + 7 slots por personagem (`equipped`); a migração deu a
    arma inicial equipada (Lutador: as Luvas, id `LeatherGloves`). **Não rode commits anteriores ao v4** (antes de `ea69b36`)
    contra o `PlayerData_Studio`: o código antigo apagaria o equipamento ao carregar.
  - Formato **v5**: fortalecimento de cada peça (`enhance`, 0 a 10). Um servidor v4 que encontra dados v5 recusa
    carregar (joga "sem salvar") e não apaga nada.
  - Formato **v6**: gema encaixada na peça (`gem`) e as pilhas do baú (`gems` com chave `"Strength:1"`, `removers`
    com chave `"1"`: texto de propósito, chave numérica viraria lista no JSON). Cada pilha ocupa 1 espaço do baú.
  - Formato **v7**: torres liberadas da conta (`towers`, lista de ids, ex.: `[2]`). Ids de 2 a 99 são aceitos mesmo
    se o servidor não conhece a torre: uma torre nova no catálogo (`Balance/Towers`) não exige versão nova.
  - Formato **v8**: história e missões da conta (`chapters`, `chaptersSeen`, `missions` com chave texto, ex.:
    `{"CrystalPath": {"step": 3, "count": 1, "done": false}}`). O `PlayerData_Studio` já está em v8: commits
    anteriores (v7) recusam carregar e jogam "sem salvar", sem apagar nada.
  - Formato **v9**: ferramentas da conta (`tools`, lista de ids texto, ex.: `["Compass"]`; ids desconhecidos ficam). O
    `PlayerData_Studio` já está em v9 (28/11): commits anteriores (v8) recusam carregar.
  - Formato **v10**: Tábuas dos Poceiros achadas (`tablets`, ids 1 a 99). O `PlayerData_Studio` já está em v10 (28/11):
    commits anteriores (v9) recusam carregar.
  - Formato **v11**: troféus da conta (`trophies`, ids texto, ex.: `["Picareta"]`; ids desconhecidos ficam). O
    `PlayerData_Studio` já está em v11 (29/11): commits anteriores (v10) recusam carregar.
  - Formato **v12**: itens da etapa "lista" das missões (`missions[id].tasks`, id do item -> contador; item que ainda
    pede conversa não aparece). O Caminho de Cristal virou 4 etapas, a 3ª uma lista (13/12); a migração dá crédito
    pelas 14 etapas antigas (`PlayerSchema.migrateCrystalPath`). O `PlayerData_Studio` já está em v12 (13/12):
    commits anteriores (v11) recusam carregar. Testar a lista: `"MissionStep"(player, "CrystalPath", 3)` abre os
    itens sem conversa; `"MissionTask"(player, "CrystalPath", "Mobs", 150)` põe um item num contador (sem contador =
    fecha de novo); `"Talk"(player, "Tanu")` libera a venda. Attributes `Mission_CrystalPath_Task_<id>` no jogador.
    Place v322 = missão em lista (3 vitórias, 150 mobs; falas aprovadas).
  - Formato **v13**: tela de personagem (`classChosen`; a migração dá `true`: só conta nova vê a escolha da 1ª vez). O
    `PlayerData_Studio` já está em v13 (13/12): commits anteriores (v12) recusam carregar. Até 4 personagens
    (`Balance/Classes.maxCharacters`); cartões das classes em `Classes.roster` (sem ClassDef em `byId` = "Em breve").
    `server/Services/CharacterService` (Remotes `ChooseClass`/`CreateCharacter`/`SelectCharacter`/`DeleteCharacter`,
    Attributes `Roster` JSON = `shared/RosterSnapshot`, `ActiveSlot`, `ChooseClass`, `ClassId`); a troca refaz o corpo
    no mesmo lugar (`LifeService.respawnInPlace`). Cliente: `client/ClassState` (classe ativa) e
    `client/Controllers/CharacterSelectController` (menu lateral "Personagens"). Testar: `"ResetClassChoice"(player)`
    abre a tela da 1ª vez; `"Roster"(player)` = JSON. O `RestoreProfile` devolve também a lista de personagens.
    HUD, teclas e painel de pontos se refazem quando `ClassId` muda (13/12).
  - Formato **v14** (13/12): classes Guerreiro, Mago e Arqueiro (`classId` novos) e as peças delas (armas e as linhas
    Ágil e Arcano). Sem migração: o formato não muda; um servidor v13 recusa carregar. O `PlayerData_Studio` já está
    em v14. Kits e números no GDD > "Números das classes novas" (`Balance/Abilities`, `Balance/Classes`).
    Efeitos e sons das habilidades: `client/Controllers/ClassFxController` (marcadores das animações de
    `scripts/animacoes-classes.py`, Remote `SkillFx` e Attributes de aura/escudo); texturas de
    `scripts/classes-texturas.py` (Image: FxLua2 `138531057074945`, FxRuna `137658482106772`, FxPena
    `87871542892257`, FxChama `115427814400646`). Peças grandes dos efeitos: `ReplicatedStorage.ClasseFxModelos`
    (Espada Colossal do Juízo do Dragão: `scripts/blender/espada_colossal.py` -> asset `140156013124438` ->
    `scripts/classes-fx-modelos.luau`; sem o modelo, o controller monta uma de blocos). Armas na mão: peça
    `Empunhada` do `scripts/blender/equipamentos.py` (Attachments `Ponta`/`Base`/`Aura` do `Equipamentos-pontos.json`,
    Attribute `CorBrilho` = cor da classe: o papel "Brilho" e a aura saem nela; "Runa" e "Brilho" são Neon em toda
    raridade: `GearVisuals.glow`). Ícones: `scripts/blender/icones_classes.py` (habilidades e armas; atlas Image
    `107516314975345`; `UiTheme.gearIcon` mostra a forma da arma). Testar uma classe: no cliente,
    `Remotes.get("CreateCharacter"):FireServer("Warrior" | "Mage" | "Archer")` (o `RestoreProfile` desfaz);
    `"ResetCooldowns"(player)` zera as recargas.
    **VFX das classes (13/12):** biblioteca `client/Vfx.luau` (malhas de efeito, anéis, tornado, raio, partículas em
    flipbook, flash, tremor, impact frame) usada pelo ClassFxController. **v3 (fechada em 14/12, ver abaixo):** a técnica dos 6
    tutoriais que o designer baixou em `Referencias de VFX/` (raiz, fora do git): malhas ENTALHADAS por ruído
    (`scripts/blender/vfx_anime.py` -> asset `87819124324262` -> `Anime_*` no cache, Neon sem textura) empilhadas em
    tons com uma camada escura (corte, onda, parede, esfera/orbe, tornado, raio) e fumaça preta atrás do brilho. As
    malhas de textura da v2 continuam nas peças de desenho fino: `scripts/blender/vfx.py` (asset `71145320118353`),
    texturas brancas de `scripts/vfx-texturas.py` (ids em `Vfx.TEX`/`PART` e no cache). Cache
    `ReplicatedStorage.ClasseFxModelos.Vfx` por `scripts/classes-vfx-modelos.luau` (rodar no Edit; vive SÓ no place:
    salvar o place depois; v355 = cache da v3). Vídeos de aprovação em `build/videos-vfx/v3/`. Textura em malha de efeito = SÓ `SurfaceAppearance` (montada no Edit, clonada no jogo).
    **Aura, não fogo (13/12, pedido do designer):** a chama de partículas do Bastião, da Veloz e da Flecha Perfurante
    "parecia pegando fogo". Três auras reprovadas no mesmo dia (cascas entalhadas `Anime_Aura1-4`: "fragmentada
    demais"; manto pintado de `scripts/blender/aura_texturas.py`: "misturou vários"; manto fluido em flipbook de
    `scripts/blender/aura_fluxo.py`, fora do git: "bem feio"). **Aura atual = tutorial do Twist VFX** que o designer
    mandou (`Referencias de VFX/`, fora do git): nuvem de camadas de partícula pequenas numa cor (pontos de luz,
    órbitas, estrelas, lascas) + brilho do corpo e das mãos + coisas deitadas no chão (anéis, brilho, névoa, círculo
    rúnico fraco) + neve de luz (`Vfx.auraBody`). Texturas de `scripts/blender/aura_particulas.py` (Image; ids em
    `Vfx.PART.Aura*`). v4 "quase lá"; v5 = faíscas (`build/videos-vfx/v7/`); **v6 = ELÉTRICA**, a pedido dele: sem
    faíscas, raios verticais numa casca em volta do corpo e arcos na frente e atrás (flipbook em modo Random: o raio
    muda de forma), luz que pisca e fumaça em coluna de fiapos que ondulam, atrás do corpo (vídeos em
    `build/videos-vfx/v8/`). **v6 APROVADA** ("ficou muito melhor... de resto ficou perfeito"). O que ele reprovou
    junto: o **redemoinho** (as colunas girando do `Vfx.wall`/`Vfx.pillar`) na ativação do Bastião, que virou um raio
    dourado caindo na espada + raios rasteiros + anéis parados (`onBastionPlant`). **Em 14/12 o giro saiu de TODAS as
    habilidades das classes** (Tempestade, Veloz, Juízo, Explosão Etérea, Proteção, Chuva, Ícaro; APROVADO: "agora sim
    as animações estão boas"): anel de choque = `Vfx.ring` (liso, não gira; o `shockwave` entalhado é espiral), runas
    com `spin` 0, raios no lugar de tornado/parede/espiral; o `pillar` já não chama o `wall`. Não use `wall`, `tornado`
    nem `spiral` em efeito novo. O Foco Interior do Lutador também ganhou a aura elétrica (azul, sem contorno; pelo Attribute
    `DamageBonusUntil`). As referências de
    `Referencias de VFX/aura-referencias-13-12/` continuam valendo para os outros efeitos ("isso vale para todo o resto").
    Malha ou textura de efeito nova se faz no **Blender aberto pelo MCP** (o designer quer ver), não só com `blender -b`.
    Receitas, o que cada tutorial ensina, regras medidas e o roteiro do vídeo de aprovação: skill
    `.claude/skills/vfx-habilidades`.
  - **Todo campo novo salvo aumenta `PlayerSchema.VERSION`** (mesmo opcional), e também todo valor novo num campo
    validado (ex.: raridade "Epic"). O servidor que acha dados de versão maior recusa carregar (joga "sem salvar")
    em vez de apagar o que não conhece.
  - **Ao publicar um VERSION novo: fechar os servidores antigos** ("Shut Down All Servers" ou "Migrate to Latest
    Update" no Creator Hub). Servidores v3 não têm a proteção e apagariam o equipamento de quem entrasse neles.
- **Ferramentas de teste (DevService, só no Studio):** no datamodel `Server`,
  `game.ServerStorage.DevTools.Invoke:Invoke("SetAttributes", player, { Defense = 100 })` e
  `...:Invoke("DamagePlayer", player, 13.8)` (devolve o dano aplicado) usam os sistemas REAIS do jogo.
  `"GiveGold"(player, n)` para testar a loja; `"SetResource"(player, "Stamina"|"Mana", n)` e
  `"SetUltimate"(player, 0-100)` para testar habilidades.
  Salvamento: `"SaveNow"(player)`, `"ReadStored"("User_<id>")` (JSON cru); testes de trava só em chaves
  `Test_...`: `"WriteStored"`, `"LoadKey"`, `"SaveKey"`, `"SessionId"`.
  Atributos e dano: `"GetStats"(player)` (distribuídos, equipamento, efetivos, Poder, máximos) e
  `"DamagePreview"(player, 100)` (dano real de um golpe base 100, sem crítico e sem a Defesa do alvo).
  Equipamento: `"ListGear"`, `"GiveGear"(player, defId, "Rare")`, `"FillChest"(player, n, defId?, raridade?)`,
  `"Equip"(player, id)`, `"Unequip"(player, slot)`. Drops: `"SampleDrops"(classe, n, torre?)`, `"SampleLoot"`,
  `"RollBossLoot"(player, sorte, torre?)`,
  `"ForceMobDrop"`, `"GoToFloor"(n, player?)` (a run do jogador, ou a única ativa), `"RejoinRun"`, `"BossEligible"`.
  Mobs: `"SpawnMob"(player, "Thrower", distância?, força?)` (mob real com IA à frente do jogador, em `workspace.DevMobs`;
  testar ataques no lobby sem entrar na torre). Os mobs do andar têm os Attributes `MobId` e `Room` (sala): contar por
  tipo e por sala direto no workspace (o chefão tem `MobId` sem `Room`).
  Bússola: `"SetTool"(player, "Compass", true/false)` (sem custo; a compra real é o Remote `BuyTool` perto do balcão;
  para onde ela aponta: Attributes `CompassTarget`/`CompassSteps` do jogador, calculados em `Dungeon/CavernPath`).
  Runs: `"Runs"()` (JSON das runs e das esperas nos portais) e `"SetAllFriends"(true)` (todos contam como amigos,
  para testar "amigo entra no meio da run": os jogadores de teste do Studio não são amigos).
  Torres (TowerService): `"UnlockTower"(player, 2)` (acesso real, salva e avisa), `"LockTower"(player, 2)`,
  `"SetLevel"(player, n)` (testar o portal trancado por nível; o `RestoreProfile` devolve o nível). A chave da torre
  só sai da missão (não há mais sorteio no chefão).
  História e missão: `"Victory"(player, torre, semPerderVida?)` (avisa história e missão como uma vitória real, sem
  jogar a torre), `"Talk"(player, npcId)` (fala com o NPC sem distância e mostra a conversa), `"UnlockChapter"`,
  `"MissionStep"(player, "CrystalPath", etapa, contador?)` (pular para uma etapa) e `"Story"(player)` (JSON).
  Forja: `"Enhance"(player, id, forçar?)` (tentativa real, cobra Gold; `true`/`false` fixa o sorteio) e
  `"SetEnhance"(player, id, nível)` (direto, sem custo). `"TransferEnhance"(player, deId, paraId)` (troca real dos
  níveis, cobra Gold).
  Gemas (regras reais, sem distância): `"BuyGem"(player, "Strength")`, `"BuyRemover"(player, nível)`,
  `"SocketGem"(player, id, atributo, nível)`, `"ExtractGem"(player, id)`, `"FuseGems"(player, atributo, nível)`; sem
  custo: `"GiveGems"(player, atributo, nível, n)` (qualquer nível: as Nv2+ ainda não caem) e
  `"GiveRemovers"(player, nível, n)`. Venda (sem distância): `"SellGear"(player, id)` (a fortalecida vale a base +
  1/3 das tentativas), `"SellGem"(player, atributo, nível)`, `"SellRemover"(player, nível)`.
  Destruir (o que o arrastar para fora da mochila pede): `"DestroyGear"(player, id)`, `"DestroyGems"(player,
  atributo, nível)` e `"DestroyRemovers"(player, nível)` (pilha inteira).
  **Testes que mexem no personagem: `"SnapshotProfile"(player)` no início e `"RestoreProfile"(player)` +
  `"SaveNow"` no fim** (devolve Gold, itens, equipamento e atributos; o personagem de teste é o save do usuário).
  O snapshot vive só na sessão de Play em que foi feito: teste que PARA e reinicia o Play (ex.: conferir o que foi
  salvo) faz antes um backup com `"ReadStored"` e no fim `"RestoreFromJson"(player, json)` + `"SaveNow"`. Gravar o
  DataStore direto pelo datamodel `Edit` não funciona (ler sim; gravar dá "Access forbidden").
  Fora do Studio o serviço não faz nada. Novos comandos de teste entram em `COMMANDS` no DevService.
- `execute_luau` NÃO compartilha os módulos do jogo: `require` de um serviço ali devolve uma cópia nova (estado
  vazio). Para testar, provoque o efeito pelo próprio jogo (ex.: `Humanoid.Health = 0` num mob dispara a
  recompensa real) e leia o resultado por Attributes/instâncias.
- Teste com 2+ jogadores: o usuário escolhe "Server & Clients" no menu ao lado do Play (barra de cima, à esquerda),
  2 clientes, Play/F7; "End Session" em qualquer janela fecha tudo (depois voltar o menu para "Test").
  Pelo MCP cada janela é um `studio_id` (sem nome); `get_studio_state` diz qual tem o foco em `Server` (servidor) e
  quais em `Client` (jogadores). Rode as chamadas UMA POR VEZ (em paralelo elas se atropelam) e, para testes de
  regras, limpe os mobs do andar no início (`Mobs:ClearAllChildren()`): personagens parados morrem entre chamadas.
  Chefão: no fim de CADA chamada, tire o jogador da arena (ele para de atacar quem está fora) e **nunca cure um
  Humanoid morto** (`Health = MaxHealth` com `Health == 0`): o LifeService passa a achá-lo vivo e não o ressuscita
  no wipe (o jogo não faz isso: poção, habilidade e nível já recusam morto). Confira `Health > 0` antes de curar.
- Testes pelo MCP: `character_navigation` leva o personagem; `user_mouse_input`/`user_keyboard_input` simulam o
  jogador; `execute_luau` no datamodel `Server` confere o resultado (vida, posição, Attributes).
- **Streaming está ligado** (`workspace.StreamingEnabled`): no cliente, peças do mundo chegam (e saem) aos poucos.
  Código do cliente não pode supor que um modelo já está inteiro: espere a peça (`DescendantAdded`) e refaça o que
  for preso a ela se ela sair e voltar (medido: o "!" dos NPCs não aparecia porque as cabeças ainda não tinham chegado).
- Interface: a janela de chat do Roblox (CoreGui) fica no canto inferior esquerdo e ENGOLE cliques da nossa UI ali
  (medido: botão sem `Activated`). Janelas grandes escondem o chat enquanto abertas (`client/ChatBlocker`). Crie
  ScreenGuis com `ZIndexBehavior = Sibling` (com Global, o fundo de uma janela de ZIndex maior cobre os próprios filhos).
- **Interface nova (30/11; documento do designer em `docs/# Ascending Labyrinths RPG — HUD.md`, por etapas com aprovação
  entre elas):** cores, letra e ids das imagens em `client/UiTheme`; peças prontas em `client/UiKit` (`canvas` = tela
  virtual de ~1400 × 760 com UIScale: tudo dentro usa px virtuais; `plate`, `window`, `bar`, `bossBar`, `slot`,
  `menuButton`); menu em `client/SideMenu`. Tela nova usa essas peças, sem cor nem fonte solta. Arte: `scripts/blender/hud.py`
  (molduras de 9 partes e ícones modelados e renderizados no Cycles numa cena própria "HUD"; `H.render([...])`,
  `H.atlas()`), `scripts/hud-barras.py` e `scripts/hud-fundo.py` → PNGs em `lobby1-claude-code/hud/` → Decals pelo Open
  Cloud (imagem nova = Decal novo; trocar o id no UiTheme). `TextScaled = true` liga o `TextWrapped` sozinho.
  Duas letras: `UiKit.title(label)` (títulos, itens, missões, chefes, NPCs e avisos) e a letra do corpo (hoje Luckiest Guy
  e Fredoka One; ver o kit Cartoon abaixo).
  **Kit Cartoon (07/12, direção "Stylized Fantasy" da ART BIBLE; substitui o Dark Metal):** `scripts/hud-cartoon.py`
  desenha as peças em tons de cinza (`lobby1-claude-code/hud/kit-cartoon/`, medidas em `medidas.json`) e o Roblox TINGE
  pelo `ImageColor3` (o contorno escuro continua escuro). Títulos em Luckiest Guy (maiúsculas; o contorno só aparece em
  texto claro ou colorido: tinta com contorno fica borrada), resto em Fredoka One (`UiKit.skinText`/`autoStroke`). O
  `skinButton` clareia o `BackgroundColor3` da lógica (`UiTheme.colors.tabActive` sai menta, `tabIdle` azul; saturação
  < 0,25 = apagado). **Ícones** (atlas 1024, células de 128, ordem de `ICON_NAMES`): `scripts/blender/icones.py` modela
  e renderiza sem abrir a janela do Blender (`"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b
  --factory-startup --python scripts/blender/icones.py -- lobby1-claude-code/hud/kit-icones-cartoon/render facetado
  [nomes...]`, ~15 s os 31) e `scripts/hud-icones.py` põe o contorno e monta `kit-icones-cartoon/Icones.png`. Ícone que o
  jogo tinge (Gema) é branco; o compartimento vazio usa a silhueta `"<Peça>Vazio"` (branca, no fim do atlas): tingir o
  ícone colorido vira borrão. A posição no atlas é a ordem: `NAMES` e depois `SILHOUETTES` do script, e o `ICON_NAMES`
  do UiTheme repete essa mesma ordem (ícone novo no fim de `NAMES` empurra as silhuetas: mude os dois juntos).
  **Texto no mundo** (nomes de lugar e de NPC, placas, "!", números de dano, "+1 VIDA"): `shared/PlaceLabel` (o servidor
  também cria letreiros), Luckiest Guy (`FONT`) ou Fredoka One (`BODY_FONT`) com `PlaceLabel.outline(label, px)` (UIStroke
  grosso; devolve o stroke para animar a transparência junto). Janelas de leitura sem canvas (Tábua, Quadro de Avisos,
  Parede dos Nomes): `UiKit.skinPanel` + `UiKit.panelRibbon` (faixa rosa meio para fora; troca a anterior) +
  `UiKit.popIn` (o tween antigo de `BackgroundTransparency` faria o fundo voltar) e `UiKit.noteCard` (cartão que cresce
  com o conteúdo, a margem fica num quadro de dentro).
  Janela Personagem (etapa 3): `UiKit.itemSlot`/`setItemBorder`/`flashItem` (compartimento com borda da raridade, +N,
  gema e quantidade), `UiKit.button` + `styleButton` (normal, primary, danger, gold, disabled), `UiKit.thousands`. Borda
  do compartimento e brilho: `scripts/hud-efeitos.py`. O círculo e o pedestal do avatar saem do `hud.py`. Dentro do
  canvas, `TextScaled`/`UITextSizeConstraint` contam px de VERDADE (no celular a janela grande fica a ~0,41): por isso o
  `TextFit` reduz o mínimo. O dano mostrado (faixa do combo, sem crítico) bate com o `"DamagePreview"`.
  **Kit "Dark Metal Minimalist" (05/12, escolha do designer entre 6 prévias; substitui o kit dourado):**
  `scripts/hud-dark-metal.py` recorta da folha `lobby1-claude-code/ideias de Interface/dark metal minimalist.png` para
  `lobby1-claude-code/hud/kit-dark-metal/` (fundo quase preto -> transparente pelo brilho; miolo das peças pequenas fica
  opaco; moldura da janela VAZADA e sem os losangos do meio dos lados, que viram 4 ornamentos). Ids e medidas em
  `UiTheme.images`/`UiTheme.kit`. Ficaram do kit dourado: atlas de ícones, célula da mochila, brilho e reflexo das barras.
  Teste de "miolo" de peça recortada: ponto com metal à esquerda, à direita, em cima e embaixo, depois de FECHAR as
  frestas da borda (dilatar ~11 px), senão uma fresta vira faixa transparente atravessando a peça. As prévias das 6
  folhas candidatas ficam em `ideias de Interface/previas`.
  Kit dourado anterior (30/11): `lobby1-claude-code/hud/kit-hud-dourado` (molduras,
  com SliceCenter e escalas no LEIA-ME) e `kit-icones-hud` (ícones). Ids e medidas em `UiTheme.images`/`UiTheme.kit`; o
  atlas de ícones sai do `scripts/hud-kit.py` (mapa nome do jogo -> arquivo do kit, na ordem do `ICON_NAMES`). A moldura
  do painel é VAZADA: a pedra (`12_textura_pedra`, Crop) vai por trás; os quadros (`UiKit.plate`) usam a mesma moldura em
  escala pequena (altura / 330, de 0,1 a 0,24). O enchimento das barras vai POR CIMA da moldura, no sulco. Os
  ornamentos de topo e base encaixam com a borda da imagem rente à da moldura (o friso coincide). Do Blender ficaram só
  o círculo, o pedestal e a plaquinha da tecla. A pasta do kit já está liberada no MCP Permissions para upload.
  **Mochila sem moldura por célula** (pedido do designer: "quadradinho por quadradinho" ficou feio): `UiKit.itemSlot(...,
  plain = true)` = a célula `13_celula_mochila` (gerada pelo designer: miolo escuro e borda de ferro escuro em chanfro,
  cheia até a borda da imagem; a versão dourada ficou em `13_celula_mochila_dourada`); encostadas, as bordas viram as divisórias. Células de 62 px sem CellPadding; o `GridBack` do
  CharacterController só aparece depois do último espaço. Tentativas descartadas: linhas douradas de 1 px (somem em
  algumas posições com a escala da tela virtual) e linhas pretas de 2 px (o designer não gostou).
  **Telas montadas à mão (Loja, Forja, conversas; etapa C1):** em vez de refazer, o `UiKit` aplica o kit por cima do
  que existe: `skinPanel` (moldura e pedra POR FORA do frame: o conteúdo não muda de lugar; o ajuste de escala da tela
  soma ~70 × 50 da moldura), `skinPlate` (linhas e seções), `skinButton` (o TextButton fica transparente e ganha a arte
  e um TextLabel "Label" que copia o Text; a BackgroundColor3 que a lógica põe vira o tom: cinza = apagado),
  `skinClose` e `skinCell` (célula da mochila atrás; a UIStroke da raridade fica). Arte filha fica em ZIndex 0. Frame com
  UIListLayout/UIPadding empurra a arte: ponha o conteúdo num quadro de dentro (menu das Crônicas). Ícone de cada tipo
  de peça: `UiTheme.slotIcons`.
  Medido: `TextWrapped = false` DEPOIS de `TextScaled = true` desliga o TextScaled (a letra caiu para 1); para encolher
  sem quebrar linha, só TextScaled + UITextSizeConstraint. Seção alta com texto no topo e no rodapé (Forja):
  `skinPlate(frame, 0.1)`. Frame com AutomaticSize e a moldura do `skinPanel` por fora cresce sem parar: tire o
  AutomaticSize e copie a altura do conteúdo (menu das Crônicas).
- **Botões de toque são do `client/TouchControls`**, não do ContextActionService (que cria no máximo 7: medido, o celular
  ficava sem Atacar nem Poção de Stamina; e as posições dele são relativas a uma área própria). No simulador de aparelho
  com entalhe, o clique por `instance_path` cai ~60 px à esquerda: teste o toque no iPad (sem entalhe).
- Balcões do lobby (loja, forja): cada janela fecha a `alcance + 6` studs do seu balcão. Balcão novo precisa ficar
  longe o bastante para duas janelas não abrirem juntas (medido: loja e forja a 22 studs abriam juntas; hoje 54).
- Botão com "Confirmar?" (janela de 3 s): no teste pelo MCP, os dois cliques vão na MESMA chamada do
  `user_mouse_input`; uma captura de tela entre eles passa dos 3 s e o segundo clique só pede confirmação de novo.
- Cliques do `user_mouse_input`: prefira `instance_path` (ex.: `LocalPlayer.PlayerGui.ShopGui.Panel.SellTab`). As
  coordenadas x/y não batem com as da `screen_capture` (medido: o clique caiu ~46 px abaixo, na linha seguinte).
  Item fora da área visível de um ScrollingFrame: role antes (`scrollDown` com o mouse sobre a lista).
- Arrastar (destruir da mochila): no `user_mouse_input`, `moveTo` com `instance_path` da célula + `mouseButtonDown`,
  dois `moveTo` com x/y (um perto, um bem fora da janela) e `mouseButtonUp`, na mesma chamada. Janelas se sobrepõem
  pela `DisplayOrder` (loja e forja 6 > Personagem 5 > HUD 0): feche a loja antes, senão a confirmação fica escondida
  atrás dela (os avisos do HUD também ficam atrás das janelas abertas).
- Texto cortado na interface: `execute_luau` no datamodel `Client` lendo `TextLabel.TextFits` acha o problema sem
  depender da captura de tela (achou o detalhe da peça com gema estourando a caixa no painel Personagem).
  Nomes de peça são longos (peça base + marca da torre; "Pulseira do Combatente de Cristal +10" tem 245 px a 14):
  título de uma linha com nome de peça usa `client/TextFit.shrinkToFit` (encolhe a letra em vez de cortar).
- Luau (verificador de tipos): local SEM anotação alarga união de literais para `string` (ex.: `local slot =
  def.slot` perde o `EquipSlot`; idem laço `for _, slot in Gear.slots`). Anote: `local slot: Types.EquipSlot = ...`,
  `for _, slot: Types.EquipSlot in ...`. Módulo que devolve tabela com campos desse tipo: declare o tipo do módulo.

## Lições de física do Roblox (medidas em playtest)

- NPC com Humanoid sem pernas: `HipHeight` precisa ser > 0. Com 0, o Humanoid fica em Freefall e desliza sem
  parar até cair do mapa. E o NPC só sobe degraus com altura <= `HipHeight` (usamos 1,2 + "pernas" decorativas
  sem colisão; com 0,5 ele travava na plataforma de spawn, de 1 stud).
- `Humanoid.MoveDirection` de NPC fica (0,0,0) no servidor mesmo andando: para saber se um mob se move, compare
  posições ao longo do tempo.
- Testes de combate pelo MCP: um teste controlado (cliente dispara o Remote, servidor mede) é mais confiável que
  mouse simulado, porque o jogador pode morrer/renascer ou estar de costas no meio do teste.
- Empurrão/dash: mudar `AssemblyLinearVelocity` não funciona em Humanoid (ele freia na hora). Use sempre
  `src/shared/Motion.luau` (`Motion.push`): `LinearVelocity` em modo Plano por um instante, com Spherecast para
  parar antes de paredes e força LIMITADA. Com `MaxForce = math.huge`, esquivar contra a parede arremessava o
  jogador (medido: 112 studs/s, 38 studs para trás).

## Notas de setup

- O `rokit add` pede confirmação interativa de "confiança". Em terminal não interativo, rode antes
  `rokit trust <owner/repo>`.
- Line endings: LF em tudo (`.gitattributes` + `line_endings = "Unix"` no StyLua). Sem isso, o git no Windows
  pode converter para CRLF e o `stylua --check` falha.
- `sourcemap.json` é gerado (luau-lsp/Rojo) e fica fora do git.
- Configuração do luau-lsp: a chave atual é `luau-lsp.studioPlugin.enabled` (`luau-lsp.plugin.enabled` está depreciada).
- O luau-lsp só mostra diagnósticos de arquivos **abertos** no editor.
- PATH: o Rokit instala em `%USERPROFILE%\.rokit\bin`. Terminais/VS Code abertos antes da instalação não enxergam
  `rojo`/`stylua`/`selene`: reinicie o VS Code.
- MCP do Studio (Windows nativo): o `%LOCALAPPDATA%\Roblox\mcp.bat` só é criado depois de ativar
  "Ativar o Studio como servidor MCP" (Assistente > Servidores MCP). Ele procura o `StudioMCP.exe` pelo registro,
  então sobrevive a atualizações do Studio. Registro (escopo de usuário):
  `claude mcp add --transport stdio --scope user Roblox_Studio -- "cmd.exe" "/c" "cd /d %LOCALAPPDATA%\Roblox && .\mcp.bat"`
- O CLI `claude` não fica no PATH quando se usa só a extensão do VS Code; o binário fica em
  `%USERPROFILE%\.vscode\extensions\anthropic.claude-code-<versão>-win32-x64\resources\native-binary\claude.exe`.
- **MCP do Blender** (Blender 5.3, pacote `mcp-for-blender`, sucessor do `blender-mcp`): `uv` instalado pelo winget
  (o `winget` não está no PATH do terminal do Claude: `%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe`), addon
  instalado com `uvx mcp-for-blender install-addon` e servidor registrado no escopo de usuário com o caminho COMPLETO do
  `uvx` (`%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_...\uvx.exe`; o VS Code aberto antes da instalação
  não enxerga o `uv` no PATH). No Blender: addon "Interface: MCP for Blender" ativo + barra lateral (N) > MCP for
  Blender > Start MCP Server; depois reiniciar o Claude Code. Telemetria do addon DESLIGADA (`telemetry_consent:
  false`, conferido): não ligar, porque ela manda prompts, código e capturas para fora. Exportação: glTF e FBX ativos;
  1 m do Blender = 1 stud no GLB (o mesmo dos geradores Python). O importador do Roblox gira 180° em Y (ver pedras).
