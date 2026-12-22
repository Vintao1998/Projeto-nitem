extends RefCounted

# Mapa 1 - Central. Projetado em 960x960 m; a planta tem 1254x1254 px.
const MAP_SIZE := 960.0
const MAP_HALF_SIZE := 480.0
const PLAN_PX := 1254.0
const WATER_CELL := 4.0
const WATER_DEPTH := -3.0
# Faixa de altura codificada em assets/mapa/altura.png (ver tools/gerar_relevo.py).
const ALT_MIN := -5.0
const ALT_RANGE := 80.0

const CITY_CENTER_PX := Vector2(627, 556)
const PEACEFUL_CENTER_PX := Vector2(645, 555)
const PEACEFUL_HALF_SIZE := 50.0

# Posições em pixels da planta (use px_to_world para converter).
const NPC_PX: Array[Vector2] = [Vector2(636, 435), Vector2(762, 545), Vector2(528, 545), Vector2(584, 636), Vector2(704, 636)]
const NPC_NAMES: Array[String] = ["FERREIRO", "NPC 2", "NPC 3", "NPC 4", "NPC 5"]
const AREA_PX: Array[Vector2] = [Vector2(634, 133), Vector2(277, 813), Vector2(1011, 818)]
const AREA_RADIUS := Vector2(62.0, 47.0)


static func px_to_world(px: Vector2) -> Vector3:
	return Vector3((px.x / PLAN_PX - 0.5) * MAP_SIZE, 0.0, (px.y / PLAN_PX - 0.5) * MAP_SIZE)


static func world_to_plan(pos: Vector3) -> Vector2:
	return Vector2((pos.x / MAP_SIZE + 0.5) * PLAN_PX, (pos.z / MAP_SIZE + 0.5) * PLAN_PX)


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
