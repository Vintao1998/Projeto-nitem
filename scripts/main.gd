extends Node3D

const GameData = preload("res://scripts/game_data.gd")
const EnemyScene = preload("res://scenes/enemy.tscn")
const ItemDropScene = preload("res://scenes/item_drop.tscn")

@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $HUD

const MapData = preload("res://scripts/map_data.gd")
const WorldMap = preload("res://scripts/world_map.gd")

const MAP_HALF_SIZE := MapData.MAP_HALF_SIZE
const BOUNDARY_HEIGHT := 16.0
const BOUNDARY_THICKNESS := 2.0
var blacksmith: Node3D
var terrain: Node3D


func _ready() -> void:
	add_to_group("main")
	get_viewport().physics_object_picking = true
	_create_terrain()
	_create_map_boundaries()
	_create_npc_markers()
	_spawn_region_enemies()
	var start := MapData.px_to_world(MapData.PEACEFUL_CENTER_PX)
	player.global_position = Vector3(start.x, terrain.height_at(start.x, start.z) + 1.0, start.z)
	player.set("respawn_position", player.global_position)
	hud.setup(self, player)


func spawn_drop(item_kind: String, item_name: String, amount: int, drop_position: Vector3, item_refine_level := 0) -> void:
	var drop := ItemDropScene.instantiate() as RigidBody3D
	drop.set("item_kind", item_kind)
	drop.set("item_name", item_name)
	drop.set("amount", amount)
	drop.set("item_refine_level", item_refine_level)
	drop.set("player", player)
	$Drops.add_child(drop)
	drop.global_position = drop_position + Vector3(randf_range(-0.75, 0.75), 2.5, randf_range(-0.75, 0.75))
	drop.apply_central_impulse(Vector3(randf_range(-1.5, 1.5), 2.5, randf_range(-1.5, 1.5)))


func _process(_delta: float) -> void:
	if is_instance_valid(blacksmith):
		hud.set_blacksmith_available(player.global_position.distance_to(blacksmith.global_position) <= 10.0)


func _create_terrain() -> void:
	terrain = WorldMap.new()
	terrain.name = "Terreno"
	$World.add_child(terrain)
	terrain.build()


func _create_map_boundaries() -> void:
	var walls: Array[Dictionary] = [
		{"name": "BoundaryWest", "position": Vector3(-MAP_HALF_SIZE.x, 0, 0), "size": Vector3(BOUNDARY_THICKNESS, BOUNDARY_HEIGHT, MAP_HALF_SIZE.y * 2.0)},
		{"name": "BoundaryEast", "position": Vector3(MAP_HALF_SIZE.x, 0, 0), "size": Vector3(BOUNDARY_THICKNESS, BOUNDARY_HEIGHT, MAP_HALF_SIZE.y * 2.0)},
		{"name": "BoundaryNorth", "position": Vector3(0, 0, -MAP_HALF_SIZE.y), "size": Vector3(MAP_HALF_SIZE.x * 2.0, BOUNDARY_HEIGHT, BOUNDARY_THICKNESS)},
		{"name": "BoundarySouth", "position": Vector3(0, 0, MAP_HALF_SIZE.y), "size": Vector3(MAP_HALF_SIZE.x * 2.0, BOUNDARY_HEIGHT, BOUNDARY_THICKNESS)},
	]
	for wall_data in walls:
		var wall := StaticBody3D.new()
		wall.name = wall_data["name"]
		wall.position = wall_data["position"]
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = wall_data["size"]
		collision.shape = shape
		wall.add_child(collision)
		$World.add_child(wall)


# Apenas marcadores de texto: os modelos dos NPCs serão adicionados depois.
func _create_npc_markers() -> void:
	for i in range(MapData.NPC_PX.size()):
		var marker := Node3D.new()
		marker.name = "NPC_%d" % (i + 1)
		marker.position = MapData.px_to_world(MapData.NPC_PX[i]) + Vector3(0, 0.5, 0)
		var label := Label3D.new()
		label.text = MapData.NPC_NAMES[i]
		label.position.y = 3.0
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 38
		label.modulate = Color(1.0, 0.82, 0.32)
		marker.add_child(label)
		$World.add_child(marker)
		if i == 0:
			marker.name = "Ferreiro"
			marker.add_to_group("blacksmith")
			blacksmith = marker


func _spawn_region_enemies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for region_index in range(MapData.AREA_PX.size()):
		var region: Dictionary = GameData.REGIONS[region_index]
		var level_range: Vector2i = region["levels"]
		var center := MapData.area_center(region_index)
		for mob_index in range(10):
			var rank := "Comum"
			var mob_name: String
			var enemy_level := rng.randi_range(level_range.x, level_range.y)
			if mob_index < 5:
				mob_name = region["commons"][mob_index]
			elif mob_index < 8:
				rank = "Subchefe"
				mob_name = region["subbosses"][mob_index - 5]
				enemy_level = level_range.y
			else:
				rank = "Chefe"
				mob_name = region["bosses"][mob_index - 8]
				enemy_level = level_range.y
			var angle := rng.randf() * TAU
			var radius := sqrt(rng.randf_range(0.05, 0.7))
			var spawn_position := _spawn_point(center, cos(angle) * MapData.AREA_RADIUS.x * radius, sin(angle) * MapData.AREA_RADIUS.y * radius)
			_spawn_mob(region_index, mob_name, rank, enemy_level, spawn_position)


func _spawn_point(center: Vector3, offset_x: float, offset_z: float) -> Vector3:
	var x := center.x + offset_x
	var z := center.z + offset_z
	return Vector3(x, terrain.height_at(x, z) + 3.0, z)


func _spawn_mob(region_index: int, mob_name: String, rank: String, enemy_level: int, spawn_position: Vector3) -> void:
	var enemy := EnemyScene.instantiate() as CharacterBody3D
	enemy.name = "Mob_%02d_%s" % [region_index + 1, mob_name.validate_node_name()]
	enemy.set("display_name", mob_name)
	enemy.set("rank", rank)
	enemy.set("enemy_level", enemy_level)
	enemy.set("region_index", region_index)
	var health := 50 + enemy_level * 8
	var damage := 3 + enemy_level
	if rank == "Subchefe":
		health *= 4
		damage *= 2
	elif rank == "Chefe":
		health *= 12
		damage *= 3
	enemy.set("maximum_health", health)
	enemy.set("attack_damage", damage)
	enemy.position = spawn_position
	$Enemies.add_child(enemy)


func schedule_mob_respawn(region_index: int, mob_name: String, rank: String, enemy_level: int, spawn_position: Vector3) -> void:
	var timer := get_tree().create_timer(18.0)
	timer.timeout.connect(_spawn_mob.bind(region_index, mob_name, rank, enemy_level, spawn_position))


func summon_mobs(region_index: int, rank: String, origin: Vector3) -> void:
	if get_tree().get_nodes_in_group("enemies").size() >= 80:
		return
	var region: Dictionary = GameData.REGIONS[region_index]
	var spawn_count := 5
	for index in range(spawn_count):
		if get_tree().get_nodes_in_group("enemies").size() >= 80:
			return
		var mob_name: String = region["commons"].pick_random()
		var spawn_offset := Vector3(randf_range(-6.0, 6.0), 2.0, randf_range(-6.0, 6.0))
		_spawn_mob(region_index, mob_name, "Comum", int(region["levels"].y), origin + spawn_offset)
	if rank == "Chefe" and get_tree().get_nodes_in_group("enemies").size() < 80:
		var subboss_name: String = region["subbosses"].pick_random()
		_spawn_mob(region_index, subboss_name, "Subchefe", int(region["levels"].y), origin + Vector3(7, 2, 0))
