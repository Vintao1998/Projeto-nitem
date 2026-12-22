extends RefCounted

# Mapa 1 - Vale da Serra. Projetado em 960x1280 m; a planta tem 864x1152 px.
const MAP_SIZE := Vector2(960.0, 1280.0)
const MAP_HALF_SIZE := Vector2(480.0, 640.0)
const PLAN_SIZE := Vector2(864.0, 1152.0)
const WATER_CELL := 4.0
const WATER_DEPTH := -3.0
# Faixa de altura codificada em assets/mapa/altura.png (ver tools/gerar_relevo.py).
const ALT_MIN := -5.0
const ALT_RANGE := 80.0

const CITY_CENTER_PX := Vector2(535, 520)
const PEACEFUL_CENTER_PX := Vector2(545, 535)
const PEACEFUL_HALF_SIZE := 50.0

# Posições em pixels da planta (use px_to_world para converter).
const NPC_PX: Array[Vector2] = [Vector2(540, 468), Vector2(612, 525), Vector2(470, 530), Vector2(520, 590), Vector2(590, 585)]
const NPC_NAMES: Array[String] = ["FERREIRO", "NPC 2", "NPC 3", "NPC 4", "NPC 5"]
# Áreas provisórias de respawn; serão redefinidas junto com as áreas de mobs.
const AREA_PX: Array[Vector2] = [Vector2(520, 80), Vector2(170, 380), Vector2(75, 955)]
const AREA_RADIUS := Vector2(62.0, 47.0)
# Pontes (extremos em px da planta); a mesma lista está em tools/gerar_relevo.py.
const BRIDGES: Array[Array] = [
	[Vector2(410, 240), Vector2(410, 290)], [Vector2(296, 452), Vector2(356, 452)],
	[Vector2(176, 625), Vector2(244, 625)], [Vector2(148, 968), Vector2(208, 968)],
	[Vector2(228, 900), Vector2(276, 900)], [Vector2(596, 340), Vector2(644, 306)],
	[Vector2(616, 535), Vector2(672, 535)], [Vector2(664, 997), Vector2(716, 997)],
]
const BRIDGE_DECK_HEIGHT := 0.5


static func px_to_world(px: Vector2) -> Vector3:
	return Vector3((px.x / PLAN_SIZE.x - 0.5) * MAP_SIZE.x, 0.0, (px.y / PLAN_SIZE.y - 0.5) * MAP_SIZE.y)


static func world_to_plan(pos: Vector3) -> Vector2:
	return Vector2((pos.x / MAP_SIZE.x + 0.5) * PLAN_SIZE.x, (pos.z / MAP_SIZE.y + 0.5) * PLAN_SIZE.y)


static func area_center(index: int) -> Vector3:
	return px_to_world(AREA_PX[index])


static func is_peaceful(pos: Vector3) -> bool:
	var c := px_to_world(PEACEFUL_CENTER_PX)
	return absf(pos.x - c.x) <= PEACEFUL_HALF_SIZE and absf(pos.z - c.z) <= PEACEFUL_HALF_SIZE


# Região de level = área de respawn mais próxima (a cidade usa a região 1).
static func get_region_index(pos: Vector3) -> int:
	var city := px_to_world(CITY_CENTER_PX)
	if Vector2(pos.x - city.x, pos.z - city.z).length() < 175.0:
		return 0
	var best := 0
	var best_d := INF
	for i in range(AREA_PX.size()):
		var c := area_center(i)
		var d := Vector2(pos.x - c.x, pos.z - c.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best
