#  Ascending Labyrinths RPG — RECONSTRUÇÃO VISUAL DO HUD
## Direção de Arte: Classic MMORPG / Dark Fantasy

Você está trabalhando no projeto  Ascending Labyrinths RPG, um RPG desenvolvido no Roblox Studio.

Sua tarefa é aprimorar e reconstruir visualmente o HUD e as interfaces do jogo, estabelecendo uma identidade visual inspirada nos MMORPGs clássicos dos anos 2000, especialmente RPGs de fantasia medieval.

**IMPORTANTE: Não quero uma interface com aparência de arte gerada por IA, dashboard futurista ou jogo mobile genérico. Quero uma interface que pareça pertencer a um MMORPG de verdade.**

Utilize a imagem de referência fornecida como orientação visual, mas não copie cegamente seus elementos. Aplique os princípios visuais descritos abaixo respeitando a arquitetura e as funcionalidades existentes no projeto.

---

# 1. IDENTIDADE VISUAL

A interface deverá seguir uma estética Classic MMORPG com elementos Dark Fantasy.

### Paleta de cores

- Preto metálico: cor predominante dos painéis.
- Cinza-chumbo: superfícies e divisórias.
- Bronze envelhecido: molduras, ornamentos e detalhes.
- Prata envelhecida: ícones e elementos de destaque.
- Azul escuro: elementos mágicos e indicadores especiais.
- Roxo: reservado para elementos mágicos, cristais e itens de raridade especial.

### Materiais e acabamentos

Priorize:
- Metal escuro envelhecido.
- Ferro trabalhado.
- Pedra escura.
- Molduras medievais.
- Ornamentos discretos nos cantos.
- Texturas sutis e superfícies pouco reflexivas.

Evite:
- Neon excessivo.
- Bordas luminosas em todos os componentes.
- Gradientes exagerados.
- Painéis com aparência de vidro futurista.
- Efeitos holográficos.
- Excesso de partículas.
- Aparência genérica de interface gerada por IA.

A interface deve ser elegante, legível e ter personalidade.

# 2. HUD PRINCIPAL

O HUD permanente deverá conter:

### Painel do jogador — canto superior esquerdo

- Nível do personagem.
- Barra de Vida.
- Barra de Stamina.
- Barra de Mana.
- Quantidade de ouro.
- Identificação do Lobby atual.

**Não colocar os atributos do personagem próximos ao nível.**

Os atributos pertencem exclusivamente à interface de personagem.

### Menu lateral

Organizar os seguintes acessos:

- Personagem.
- Inventário.
- Missões.
- Mapa.
- Configurações.
- Sair.

Utilizar ícones simples, com aparência medieval, mantendo uma hierarquia visual clara.

### Minimapa

Manter no canto superior direito.

Utilizar moldura metálica medieval, com boa legibilidade e sem efeitos luminosos exagerados.

### Rastreador de missões

Exibir:
- Nome da missão.
- Objetivo atual.
- Progresso.

Manter o painel compacto.

### Barra de habilidades

Posicionar na parte inferior central.

Exibir:
- Teclas de atalho.
- Ícones das habilidades.
- Quantidade de consumíveis.
- Indicadores de recarga, caso já existam no sistema.

Os slots devem parecer compartimentos de inventário de um MMORPG clássico.

# 3. JANELA DE PERSONAGEM

Esta é uma das partes mais importantes da reconstrução.

A janela deverá ter três regiões visuais:

### A. Personagem

O avatar Roblox deverá ficar centralizado na região esquerda da janela.

Atrás dele, criar um círculo mágico com:
- Runas discretas.
- Geometria circular.
- Aparência de pedra ou magia ancestral.
- Iluminação azul escura e sutil.
- Animação lenta de rotação, caso seja viável.

O círculo mágico deve complementar o personagem, não competir com ele.

### B. Equipamentos

Distribuir os slots de equipamentos nas laterais do personagem.

Manter os espaços para:
- Capacete.
- Armadura.
- Luvas.
- Calças.
- Botas.
- Arma.
- Acessórios.
- Colar.

Respeitar os slots e os sistemas de equipamentos já existentes.

### C. Atributos

**ATENÇÃO: Os atributos devem ficar abaixo do personagem, e não em uma coluna lateral ou próximos ao nível do jogador.**

Criar uma faixa horizontal organizada abaixo do avatar.

Apresentar:
- Vida.
- Stamina.
- Mana.
- Dano.
- Defesa.
- Crítico.

Cada atributo deverá possuir:
- Ícone próprio.
- Nome.
- Valor atual.

Utilizar separadores discretos e boa distribuição de espaço.

Os valores devem ser facilmente identificáveis sem precisar de efeitos luminosos.

# 4. INVENTÁRIO

O inventário deverá manter uma estética consistente com a janela de personagem.

Elementos:
- Grade de slots.
- Ícones dos itens.
- Quantidade de itens.
- Categorias.
- Ouro disponível.
- Informações do item selecionado.

Categorias:
- Todos.
- Armas.
- Equipamentos.
- Consumíveis.
- Materiais.

Ao selecionar um item, exibir seus detalhes em uma área própria.

Diferenciar raridades por cores, mas sem transformar toda a interface em um painel neon.

# 5. ANIMAÇÕES E INTERAÇÕES

As animações devem ser discretas e funcionais.

Exemplos:
- Abrir e fechar janelas suavemente.
- Pequena resposta visual ao passar o mouse sobre botões.
- Destaque sutil para itens selecionados.
- Rotação lenta do círculo mágico.
- Feedback visual ao equipar ou remover equipamentos.

Não utilizar animações excessivamente chamativas.

# 6. RESPONSIVIDADE E PERFORMANCE

O jogo também precisa funcionar em dispositivos móveis.

Portanto:
- Evitar interfaces com dimensões fixas que quebrem em outras resoluções.
- Utilizar corretamente UIScale, UIAspectRatioConstraint e outras ferramentas nativas quando necessário.
- Considerar diferentes proporções de tela.
- Garantir que os elementos importantes não sejam encobertos.
- Evitar excesso de objetos, partículas e atualizações desnecessárias.

A interface deve ser leve e otimizada para Roblox.

# 7. REGRAS IMPORTANTES DE DESENVOLVIMENTO

Antes de modificar qualquer coisa:

1. Analise a estrutura atual do projeto.
2. Identifique todos os ScreenGuis, Frames, LocalScripts, ModuleScripts e sistemas responsáveis pelo HUD.
3. Identifique como os dados do jogador são obtidos e atualizados.
4. Entenda como funcionam os atributos, equipamentos, inventário, habilidades e missões.
5. Identifique quais componentes podem ser reaproveitados.

**Não recrie sistemas de gameplay que já funcionam.**

Não altere:
- Fórmulas de atributos.
- Progressão de níveis.
- Sistema de equipamentos.
- Sistema de inventário.
- Sistema de habilidades.
- Comunicação entre cliente e servidor.
- Estruturas de dados existentes.

O objetivo é reconstruir a camada visual, preservando a lógica de negócio.

Se alguma funcionalidade precisar de alteração estrutural, explique o motivo antes de executá-la.

# 8. METODOLOGIA DE EXECUÇÃO

Trabalhe em etapas pequenas e verificáveis.

### Etapa 1 — Auditoria
Analise o projeto e apresente:
- Estrutura atual do HUD.
- Scripts envolvidos.
- Componentes que podem ser reaproveitados.
- Problemas visuais e estruturais identificados.
- Plano de implementação.

Não modifique arquivos nesta etapa.

### Etapa 2 — HUD permanente
Reconstrua o HUD principal seguindo a identidade visual definida.

### Etapa 3 — Janela de personagem
Implemente a nova janela com personagem centralizado, círculo mágico e atributos abaixo dele.

### Etapa 4 — Inventário
Aplique a mesma identidade visual ao inventário.

### Etapa 5 — Polimento
Revise animações, transições, responsividade e performance.

Ao concluir cada etapa:
- Informe os arquivos modificados.
- Explique o que foi alterado.
- Informe quais funcionalidades foram preservadas.
- Execute os testes possíveis.
- Aguarde minha aprovação antes de avançar para a próxima etapa.

# 9. DIRETRIZ FINAL

Quero que o  Ascending Labyrinths RPG tenha uma identidade visual reconhecível.

Imagine a interface de um MMORPG clássico, com janelas de metal envelhecido, ícones medievais, barras tradicionais e painéis escuros.

O cenário já possui sua própria personalidade visual, com cristais roxos e ambientes de fantasia sombria.

A interface deve complementar esse mundo, sem disputar atenção com ele.

**Menos efeitos, mais personalidade. Menos futurismo, mais RPG.**

Não quero apenas uma interface bonita em uma imagem. Quero uma interface real, funcional, organizada e sustentável dentro do Roblox Studio.
