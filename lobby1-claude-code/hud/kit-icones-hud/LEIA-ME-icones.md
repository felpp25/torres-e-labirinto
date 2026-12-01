# Ícones do HUD — Ascending Labyrinths (folha 2, 30/11)

58 peças recortadas da folha de ícones, com fundo transparente e bordas limpas.
Os **ícones** estão centralizados em telas **quadradas** (147–199 px), então todos usam o mesmo tamanho na interface sem distorcer. As **molduras** ficam no tamanho original.

## Como usar no Roblox
- `ImageLabel` com `ScaleType = Fit`, ocupando cerca de **70% do slot** (slot de 88 px → ícone de 62 px).
- **Slot de equipamento vazio:** mostrar o ícone do slot apagado, com `ImageColor3 = (90, 90, 100)` e `ImageTransparency = 0.45`. Quando houver item, trocar pelo ícone do item com cor normal.
- **Slot bloqueado** (item de outra classe): ícone apagado como acima + cadeado por cima.
- **Brilho de raridade:** `20_brilho_radial.png` do kit atrás do ícone, na cor da raridade.

## Uso sugerido de cada ícone
Sugestões. O Filipe confirma o que não estiver definido no GDD.

| Grupo | Arquivo → uso |
| --- | --- |
| **Status** | `coracao` Vida · `raio` Stamina · `gota_mana` Mana · `espada` Dano · `escudo` Defesa · `estrela` Crítico · `moeda` Moedas |
| **Atributos** | `punho` FOR · `coracao_gema` VIT · `grimorio` INT · `olho` SAB · `asa` DES · `escudo` DEF · `diamante` SOR |
| **Slots de equipamento** | `elmo` Capacete · `peitoral` Peitoral · `calca` Calça · `bota` Botas · `luva` Luvas · `anel` Pulseira · `colar` Colar |
| **Menu lateral** | `elmo_espartano` Personagem · `pergaminho` Missões · `bt_bolsa` Mochila · `bt_bussola` Mapa · `bt_engrenagem` Configurações · `bt_trofeu` Recordes/Conquistas · `bt_espadas` Classe/Combate |
| **Missões** | `exclamacao` missão nova · `check` concluída · `losango_gema` marcador da missão ativa · `ampulheta` tempo/recarga |
| **Consumíveis (hotbar)** | `pocao_vermelha` vida · `pocao_azul` mana · `pocao_amarela` stamina |
| **Habilidades (Lutador, hotbar)** | `bota_espinhos` · `luva` · `olho` · `braco_gancho` · `tres_punhos` · `punho` (no lugar dos ícones atuais da hotbar) |
| **Itens da mochila** | `manopla_cristal` · `bota_espinhos` · `pingente` · `diamante` |
| **Materiais** | `cristal_fogo` · `cristal_gelo` · `cristal_verde` · `cristal_roxo` (ex.: materiais da Forja do Brokk) |
| **Outros** | `coroa` 1º lugar / Marco dos Recordes · `mascara_demonio` chefão · `medalhao_caveira` monstros derrotados · `medalhao_garra` bestiário |
| **Brasões** | `brasao_vermelho` · `brasao_flor_lis` · `brasao_caveira` · `brasao_cristal` · `brasao_coroa` (emblemas de rank ou guilda) |

## Molduras extras
`moldura_barra`, `moldura_barra_fina`, `moldura_botao_grande`, `moldura_botao_gema`, `moldura_anel` e `moldura_slot` são versões menores das peças do kit principal.
Use em **tamanho fixo** (`ScaleType = Fit`). Para esticar (painel, barras, botões), use as do kit principal, que já têm o `SliceCenter` medido. A `moldura_botao_gema` tem uma gema no meio e deforma se for esticada.
Boa opção: `moldura_barra_fina` como barra de EXP do painel Personagem, em tamanho fixo.
