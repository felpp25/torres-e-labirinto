# Kit de interface — Ascending Labyrinths (versão dourada, 30/11)

Peças recortadas da folha gerada no ChatGPT, com o fundo removido. Todas têm até 1024 px.
Medidas em **pixels da imagem original**. No Roblox, o `SliceCenter` usa essas medidas e o `SliceScale` ajusta a espessura na tela.

## Peças que esticam (ScaleType = Slice)

| Arquivo | Tamanho | SliceCenter | SliceScale sugerido | Observação |
| --- | --- | --- | --- | --- |
| `01_moldura_painel.png` | 500×631 | `Rect.new(135,160,365,471)` | 0,75 (painel 1120×640) | Miolo **vazado**. Área de conteúdo: 47 px da esquerda e da direita, 75 do topo, 62 de baixo (× SliceScale) |
| `02_aba_titulo.png` | 452×165 | `Rect.new(165,55,395,110)` | 0,66 | O texto começa em x = 165 × SliceScale (depois da estrela) |
| `04_botao_menu.png` | 432×124 | `Rect.new(85,45,347,79)` | 0,56 (botão 260×70) | Também serve de caixa da missão ativa |
| `05_botao_menu_selecionado.png` | 432×123 | `Rect.new(85,45,347,78)` | 0,56 | Já vem com brilho na borda |
| `06_barra_moldura.png` | 741×108 | `Rect.new(80,40,661,68)` | altura ÷ 108 (0,31 para 34 px) | Preenchimento **por cima** da moldura, de x = 53×s até largura − 61×s, de y = 26×s até altura − 29×s |
| `11_divisor.png` | 261×68 | `Rect.new(62,26,199,42)` | 0,6 | Para divisor vertical: `Rotation = 90` |

## Peças sobrepostas (ScaleType = Fit)

| Arquivo | Tamanho | Onde |
| --- | --- | --- |
| `01b_ornamento_topo.png` | 240×100 | Centro do topo da moldura. `AnchorPoint (0.5, 0)`, tamanho × SliceScale |
| `01c_ornamento_base.png` | 240×100 | Centro da base. `AnchorPoint (0.5, 1)` |
| `11b_divisor_gema.png` | 92×68 | Centro do divisor |

As gemas do meio foram tiradas da moldura e do divisor de propósito. Se ficassem, elas se deformariam quando o painel esticasse.

## Peças de tamanho fixo (ScaleType = Fit)

| Arquivo | Tamanho | Uso na tela |
| --- | --- | --- |
| `03_slot_inventario.png` | 320×311 | Slots de equipamento, 88 px |
| `09_slot_hotbar.png` | 231×233 | Hotbar 96 px; slots da mochila 64 px |
| `07_losango_nivel.png` | 310×349 | Nível, 150 px de largura |
| `08_anel_bussola.png` | 311×339 | Bússola, 230 px. Miolo vazado: minimapa ou fundo escuro por baixo |
| `10_botao_fechar.png` | 110×113 | 48 px |

## Texturas

| Arquivo | Uso |
| --- | --- |
| `12_textura_pedra.png` (621×468) | Fundo do painel, **atrás** da moldura, ocupando a área de conteúdo + 4 px. `ScaleType = Stretch` |
| `20_brilho_radial.png` (branco) | Brilho atrás de botões, barras, ícones e personagem. `ImageColor3` = cor do brilho, `ImageTransparency` 0,5–0,7 |
| `21_vinheta.png` (branco) | Tela inteira quando o painel abre. `ImageColor3` preto, transparência ~0,1 |
| `22_reflexo_barra.png` (branco) | Por cima do preenchimento das barras, mesmo tamanho dele |

## Ordem das camadas (ZIndex)
- **Painel:** escurecer + vinheta → textura de pedra → moldura → ornamentos → conteúdo → aba do título → fechar.
- **Barra:** moldura → preenchimento (`Frame` com `ClipsDescendants` + `UIGradient`) → reflexo → texto.
- **Botão:** brilho (se selecionado) → imagem do botão → texto.

`preview_hud.png` mostra como as peças ficam montadas (simulação; a fonte do preview é provisória).
