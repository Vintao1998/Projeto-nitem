# Nitem Online — protótipo 3D para Godot 4.8

Protótipo local e jogável para Android/Godot Editor. Abra `project.godot` pelo
editor Godot 4.8 e execute a cena principal.

## Controles

- Toque no direcional e arraste para se mover; tocar sem arrastar não movimenta.
- Arraste uma área livre do cenário para orbitar a câmera; use dois dedos para zoom.
- No PC, segure o botão direito e arraste para mover a câmera; use a roda do mouse para zoom.
- **ATACAR**: golpe no inimigo ao alcance.
- Seis botões circulares cercam o botão central **ATACAR**.
- Cinco espaços rápidos vazios no centro inferior; arraste consumíveis do inventário até eles ou toque para usar. A janela integrada também tem espaços rápidos fixos para receber os itens.
- O botão de baú e a opção Personagem no menu abrem a mesma janela de personagem e inventário, com atributos, prévia 3D e armazenamento de 45 espaços. Role a janela para ver todos os itens.
- A prévia usa o modelo provisório do jogo e mostra a arma atual, inclusive suas mudanças de refino. Os demais espaços de equipamento são apenas marcadores para sistemas futuros.
- As coordenadas X/Z atuais aparecem abaixo do minimapa.
- HUD com HP e MP; a barra de stamina foi removida da interface.
- Minimapa circular clicável com o terreno (relevo sombreado, água, trilhas e montanhas) numa área de 100 × 100 m ao redor do jogador; o norte fica no topo. O mapa completo mostra a ilha inteira e sua posição.
- Velocidades de movimento e ataque têm bônus base de 50% e limite de 250%; Defesa também aumenta a velocidade de movimento.
- Barra de HP do inimigo aparece sobre o alvo atacado.
- O botão superior **MENU** abre personagem/inventário, bônus, habilidades, missões e mapa. A escolha provisória de classe, arma e doutrina está em habilidades.
- A forja abre ao se aproximar do NPC Ferreiro na praça central.
- Teclado: WASD/setas, J para ataque, K para a primeira habilidade.

## Sistemas incluídos

- HUD com HP, mana, nível, moedas e quatro anéis de EXP.
- Minimapa com o terreno do Mapa 1, Ferreiro, NPCs, áreas de respawn e mobs próximos.
- Quatro classes, duas doutrinas por classe e os bancos de habilidades do GDD.
- 50 mobs de protótipo: 5 comuns, 3 subchefes e 2 chefes em cada região.
- Combate local, perseguidores, progressão até nível 40 e quatro pontos por nível.
- Inventário, poções, moedas, materiais, drops e reciclagem/fusão.
- Moedas e itens de mobs caem no chão e são coletados ao tocar/clicar neles de perto.
- Refino +0 a +10 com probabilidades do GDD, proteção contra destruição e
  brilho visual a partir de +5.
- Mapa 1 – Central de 960 × 960 m com relevo (colinas e montanhas de até ~40 m), praça central plana, trilhas, rio em anel e mar bloqueados (ver seção abaixo).
- Progressão de nível com três vezes mais XP necessária do que a configuração anterior.

## Atributos e bônus

- Força: cada ponto concede 5–7 de ataque físico. O intervalo exibido inclui bônus temporários e o ajuste provisório da arma.
- Vitalidade: cada ponto concede 30 de HP máximo e 0,3% do HP máximo em regeneração a cada 3 segundos. Frações de HP são acumuladas.
- Defesa: cada ponto concede 2 de defesa, 0,4 de evasão e 2% de velocidade de movimento. Cada ponto de defesa reduz 3 de dano físico; depois, cada 2 pontos de evasão reduzem o dano restante em 1%, sem sorteio. O dano recebido é de pelo menos 1.
- Inteligência: cada ponto concede 30 de MP máximo, 1% de proteção mágica e 1% de ataque mágico. No protótipo, o ataque mágico aumenta o dano das habilidades ofensivas de Mago e Bruxo. A proteção já é aplicada ao dano mágico, mas os inimigos atuais causam apenas dano físico.
- As resistências são limitadas a 100%. A proteção temporária de habilidades é aplicada depois das demais reduções. Os limites de velocidade são de 250% de bônus.
- O painel separa pontos base e bônus de atributos; equipamentos com bônus de atributo ainda não foram implementados.

O nome é provisório; honra e clã aguardam implementação. O tempo de jogo ativo é salvo localmente no dispositivo a cada 30 segundos, ao pausar e ao sair. **Somente o tempo de jogo é persistido:** personagem, nível, itens e demais progressos ainda não são salvos entre sessões.

O Guerreiro usa o modelo 3D estático `assets/models/guerreiro/guerreiro.glb` (sem esqueleto/animações). O Ninja usa `assets/models/ninja/ninja.glb`, com esqueleto e animações (andar, correr, golpe corpo a corpo e tiro de arco; controladas por `scripts/character_animator.gd`). O Bruxo usa `assets/models/bruxo/bruxo.glb`, com animações de parado, andar, correr e combo de ataque. O Mago usa `assets/models/mago/mago.glb` (parado, andar, correr e ataque). Os mobs ainda usam formas 3D provisórias; habilidades têm efeitos
de protótipo. Multiplayer, arte final, animações exclusivas e regras completas
de estados/CC são etapas posteriores.

## Itens

O catálogo fica em `scripts/item_data.gd` (nome, nível, ataque, ataque mágico, classes, ícone e modelo 3D). Primeiro item: **Espada de Madeira +0** (nível 0, ataque 15–20, ataque mágico 10–15; Guerreiro, Ninja e Bruxo — o Mago não pode usar). Para adicionar um item: coloque o ícone em `assets/icons/items/`, o GLB em `assets/models/items/` e registre uma entrada em `ITEMS`. O ajuste da empunhadura fica em `HAND_GRIP_ROTATION` / `STATIC_GRIP_ROTATION` (`scripts/player.gd`). O GLB da espada tem ~11 MB; vale reduzir texturas para mobile.

A Espada de Madeira +0 é a arma inicial de Guerreiro, Ninja e Bruxo (Shura) e ocupa 2 espaços na vertical no armazenamento (`ItemData.slot_size`).

## Mapa 1 – Central

Ilha de 960x960 m baseada na planta `assets/mapa/mapa_central_referencia.png` (1254x1254 px).

- A planta é só referência de layout; o jogo e o minimapa não a usam como imagem.
- Texturas CC0 (ambientCG) em `assets/mapa/texturas/`.
- Conversão planta → mundo: `x = (px/1254 - 0.5) * 960`, `z = (py/1254 - 0.5) * 960` (norte = -z). Helper: `MapData.px_to_world()` em `scripts/map_data.gd`.
- `assets/mapa/agua.png`: máscara de água/área bloqueada (célula = 4 m). `assets/mapa/splat.png`: mistura de grama/caminho/areia/pedra. Ambos são gerados por `tools/gerar_mapa.py` (precisa de numpy, scipy e pillow).
- `assets/mapa/altura.png`: relevo (grade 241×241, 16 bits em R/G) e `assets/mapa/minimapa.png`: minimapa 1024×1024 sombreado. Ambos são gerados por `tools/gerar_relevo.py` (depende de `agua.png` e `splat.png`; precisa de numpy, scipy e pillow). Maciços montanhosos ficam nos cantos externos; a praça, as áreas de respawn e as trilhas ficam planas. O declive é limitado a ~40°.
- O terreno usa rocha em encostas íngremes e neve acima de ~35 m (shader em `scripts/world_map.gd`); `height_at(x, z)` devolve a altura do chão.
- Terreno, paredes invisíveis no mar/rio e o mar estão em `scripts/world_map.gd`. Texturas realistas: preencha `tex_grass`, `tex_path`, `tex_sand`, `tex_stone` no shader.
- Marcadores de NPC, áreas de respawn (3 regiões de mobs) e área pacífica estão em `scripts/map_data.gd`.
- Objetos (prédios, pontes, árvores) ainda não existem: serão adicionados como GLB com coordenadas da planta.
