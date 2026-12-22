# Mobs

Pasta para organizar os mobs antes de implementá-los no jogo.

- `mobs.csv`: planilha (separador `;`, abre direto no Excel). Colunas: Código do mob, Nome, Tipo, Nível, Raça, HP, DEF, ATK.
  Hoje contém os 50 mobs de protótipo (`REGIONS` em `scripts/game_data.gd`). Código = região + número (`R1-01`).
  Nível dos Normais é a faixa da região; Raça, HP, DEF e ATK ainda estão em branco.
- Coloque aqui também modelos, ícones e anotações dos mobs (por exemplo `mobs/modelos/`).

## Tipos

| Tipo | Comportamento |
|---|---|
| Normal | Mob básico; ataca se houver interação |
| Valente | Mais forte e resistente; ataca se houver interação |
| Rancoroso | Mais forte e resistente; ataca se o jogador estiver próximo |
| Sub-chefe | Bem mais forte, pouca resistência; ataca se houver interação; 2 golpes |
| Chefe | Muita força, resistência e regeneração de HP; ataca se o jogador chegar próximo; 4 golpes |
| Estrutura | Estático (pedra, pilar etc.), não ataca; muito HP (mín. 3 jogadores), regenera HP e evoca mobs que perseguem o jogador mais próximo |

No jogo atual os tipos existentes são Comum (= Normal), Subchefe e Chefe.
