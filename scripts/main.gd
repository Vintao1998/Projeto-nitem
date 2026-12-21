extends Node3D

const GameData = preload("res://scripts/game_data.gd")
const EnemyScene = preload("res://scenes/enemy.tscn")
const ItemDropScene = preload("res://scenes/item_drop.tscn")

@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $HUD

const MAP_HALF_SIZE := 360.0
const REGION_DEPTH := 144.0
const WORLD_SCALE := 3.0
const BOUNDARY_HEIGHT := 8.0
const BOUNDARY_THICKNESS := 2.0
var blacksmith: Node3D


func _ready() -> void:
	add_to_group("main")
	get_viewport().physics_object_picking = true
	_create_map_boundaries()
	_create_region_terrain()
	_create_landscape()
	_create_blacksmith()
	_spawn_region_enemies()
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


func _create_map_boundaries() -> void:
	var walls: Array[Dictionary] = [
		{"name": "BoundaryWest", "position": Vector3(-MAP_HALF_SIZE, 4.5, 0), "size": Vector3(BOUNDARY_THICKNESS, BOUNDARY_HEIGHT, MAP_HALF_SIZE * 2.0)},
		{"name": "BoundaryEast", "position": Vector3(MAP_HALF_SIZE, 4.5, 0), "size": Vector3(BOUNDARY_THICKNESS, BOUNDARY_HEIGHT, MAP_HALF_SIZE * 2.0)},
		{"name": "BoundaryNorth", "position": Vector3(0, 4.5, -MAP_HALF_SIZE), "size": Vector3(MAP_HALF_SIZE * 2.0, BOUNDARY_HEIGHT, BOUNDARY_THICKNESS)},
		{"name": "BoundarySouth", "position": Vector3(0, 4.5, MAP_HALF_SIZE), "size": Vector3(MAP_HALF_SIZE * 2.0, BOUNDARY_HEIGHT, BOUNDARY_THICKNESS)},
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


func _create_region_terrain() -> void:
	for index in range(GameData.REGIONS.size()):
		var region: Dictionary = GameData.REGIONS[index]
		var ground_mesh := BoxMesh.new()
		ground_mesh.size = Vector3(MAP_HALF_SIZE * 2.0, 0.04, REGION_DEPTH)
		var material := StandardMaterial3D.new()
		material.albedo_color = region["color"]
		material.roughness = 0.95
		ground_mesh.material = material
		var region_mesh := MeshInstance3D.new()
		region_mesh.name = "Region_%02d_%s" % [index + 1, region["name"].replace(" ", "_")]
		region_mesh.mesh = ground_mesh
		region_mesh.position = Vector3(0, 0.52, MAP_HALF_SIZE - REGION_DEPTH * (float(index) + 0.5))
		$World.add_child(region_mesh)


func _create_landscape() -> void:
	var decoration := Node3D.new()
	decoration.name = "BrazilianLandscape"
	decoration.scale = Vector3(WORLD_SCALE, 1.0, WORLD_SCALE)
	$World.add_child(decoration)

	_add_flat_mesh(decoration, "MainTrail", Vector3(8, 0.025, 240), Vector3(0, 0.555, 0), Color(0.52, 0.43, 0.28))
	_add_flat_mesh(decoration, "CityRoad", Vector3(180, 0.025, 7), Vector3(0, 0.555, 0), Color(0.52, 0.43, 0.28))
	_add_flat_mesh(decoration, "CityPlaza", Vector3(32, 0.035, 30), Vector3(0, 0.56, 0), Color(0.61, 0.51, 0.34))

	var water_sections := [
		{"position": Vector3(29, 0.565, -4), "size": Vector3(18, 0.06, 47), "rotation": deg_to_rad(-12.0)},
		{"position": Vector3(38, 0.565, 25), "size": Vector3(32, 0.06, 16), "rotation": deg_to_rad(20.0)},
		{"position": Vector3(20, 0.565, -34), "size": Vector3(27, 0.06, 15), "rotation": deg_to_rad(-22.0)},
	]
	for section in water_sections:
		var water_material := StandardMaterial3D.new()
		water_material.albedo_color = Color(0.06, 0.52, 0.65)
		water_material.roughness = 0.22
		water_material.metallic = 0.12
		var water_mesh := BoxMesh.new()
		water_mesh.size = section["size"]
		water_mesh.material = water_material
		var surface := MeshInstance3D.new()
		surface.name = "DecorativeWater"
		surface.mesh = water_mesh
		surface.position = section["position"]
		surface.rotation.y = section["rotation"]
		decoration.add_child(surface)

		var water_blocker := StaticBody3D.new()
		water_blocker.name = "WaterAccessBlocker"
		water_blocker.position = section["position"]
		water_blocker.position.y = BOUNDARY_HEIGHT * 0.5 + 0.5
		water_blocker.rotation.y = section["rotation"]
		var blocker_shape := CollisionShape3D.new()
		var blocker_box := BoxShape3D.new()
		blocker_box.size = Vector3(section["size"].x, BOUNDARY_HEIGHT, section["size"].z)
		blocker_shape.shape = blocker_box
		water_blocker.add_child(blocker_shape)
		decoration.add_child(water_blocker)

	_create_city_buildings(decoration)
	_create_dungeon_gates(decoration)
	_create_vegetation(decoration)


func _add_flat_mesh(parent: Node3D, node_name: String, mesh_size: Vector3, mesh_position: Vector3, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	var box_mesh := BoxMesh.new()
	box_mesh.size = mesh_size
	box_mesh.material = material
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	mesh_instance.mesh = box_mesh
	mesh_instance.position = mesh_position
	parent.add_child(mesh_instance)
	return mesh_instance


func _create_city_buildings(parent: Node3D) -> void:
	var building_positions := [
		Vector3(-22, 3, -18), Vector3(22, 3, -18),
		Vector3(-22, 3, 18), Vector3(22, 3, 18),
		Vector3(-42, 2.5, 0), Vector3(45, 2.5, 0),
	]
	for index in range(building_positions.size()):
		var building_color := Color(0.42, 0.27, 0.16) if index % 2 == 0 else Color(0.54, 0.37, 0.2)
		_add_flat_mesh(parent, "TownHouse_%02d" % index, Vector3(12, 6, 10), building_positions[index], building_color)
		var roof := _add_flat_mesh(parent, "ThatchedRoof_%02d" % index, Vector3(13, 1, 11), building_positions[index] + Vector3(0, 3.5, 0), Color(0.28, 0.19, 0.12))
		roof.rotation.z = deg_to_rad(3.0)
		var building_blocker := StaticBody3D.new()
		building_blocker.name = "TownHouseBlocker_%02d" % index
		building_blocker.position = building_positions[index]
		var building_collision := CollisionShape3D.new()
		var building_shape := BoxShape3D.new()
		building_shape.size = Vector3(12, 6, 10)
		building_collision.shape = building_shape
		building_blocker.add_child(building_collision)
		parent.add_child(building_blocker)


func _create_dungeon_gates(parent: Node3D) -> void:
	var local_map_half_size := MAP_HALF_SIZE / WORLD_SCALE
	var local_region_depth := REGION_DEPTH / WORLD_SCALE
	for index in range(GameData.REGIONS.size()):
		var region: Dictionary = GameData.REGIONS[index]
		var level_range: Vector2i = region["levels"]
		var z_position := local_map_half_size - local_region_depth * (float(index) + 0.5) - 16.0
		var side := -1.0 if index % 2 == 0 else 1.0
		var x_position := side * 96.0
		for post_side in [-1.0, 1.0]:
			_add_flat_mesh(parent, "DungeonStone", Vector3(2.5, 7, 2.5), Vector3(x_position + post_side * 4.0, 3.5, z_position), Color(0.32, 0.31, 0.27))
		_add_flat_mesh(parent, "DungeonLintel", Vector3(10, 2, 2.5), Vector3(x_position, 7.5, z_position), Color(0.25, 0.24, 0.21))
		var label := Label3D.new()
		label.text = "MASMORRA\nNÍVEL %d" % level_range.y
		label.position = Vector3(x_position, 9.0, z_position)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 30
		parent.add_child(label)


func _create_vegetation(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 93421
	var tree_positions: Array[Vector3] = []
	var attempts := 0
	while tree_positions.size() < 90 and attempts < 600:
		attempts += 1
		var x := rng.randf_range(-108.0, 108.0)
		var z := rng.randf_range(-112.0, 112.0)
		if absf(x) < 12.0 or (absf(x) < 56.0 and absf(z) < 24.0) or (x > 12.0 and x < 58.0 and absf(z) < 50.0):
			continue
		tree_positions.append(Vector3(x, 0.0, z))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 3.4
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.31, 0.19, 0.1)
	trunk_mesh.material = trunk_material
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.0
	crown_mesh.height = 2.0
	var crown_material := StandardMaterial3D.new()
	crown_material.albedo_color = Color(0.12, 0.32, 0.14)
	crown_material.roughness = 0.95
	crown_mesh.material = crown_material
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = trunk_mesh
	trunks.instance_count = tree_positions.size()
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.mesh = crown_mesh
	crowns.instance_count = tree_positions.size()
	for index in range(tree_positions.size()):
		var position: Vector3 = tree_positions[index]
		var tree_scale := rng.randf_range(0.8, 1.4)
		trunks.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3(tree_scale, tree_scale, tree_scale)), position + Vector3(0, 1.7 * tree_scale, 0)))
		crowns.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3(2.0, 2.1, 2.0) * tree_scale), position + Vector3(0, 4.0 * tree_scale, 0)))
	var trunk_instance := MultiMeshInstance3D.new()
	trunk_instance.name = "BrazilianTreeTrunks"
	trunk_instance.multimesh = trunks
	parent.add_child(trunk_instance)
	var crown_instance := MultiMeshInstance3D.new()
	crown_instance.name = "BrazilianTreeCanopies"
	crown_instance.multimesh = crowns
	parent.add_child(crown_instance)

	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.7
	bush_mesh.height = 1.1
	var bush_material := StandardMaterial3D.new()
	bush_material.albedo_color = Color(0.22, 0.42, 0.19)
	bush_mesh.material = bush_material
	var bushes := MultiMesh.new()
	bushes.transform_format = MultiMesh.TRANSFORM_3D
	bushes.mesh = bush_mesh
	bushes.instance_count = 65
	var bush_index := 0
	var bush_attempts := 0
	while bush_index < bushes.instance_count and bush_attempts < 500:
		bush_attempts += 1
		var bush_x := rng.randf_range(-108.0, 108.0)
		var bush_z := rng.randf_range(-112.0, 112.0)
		if absf(bush_x) < 10.0 or (absf(bush_x) < 56.0 and absf(bush_z) < 24.0) or (bush_x > 10.0 and bush_x < 60.0 and absf(bush_z) < 52.0):
			continue
		var bush_position := Vector3(bush_x, 0.7, bush_z)
		var bush_scale := rng.randf_range(0.6, 1.5)
		bushes.set_instance_transform(bush_index, Transform3D(Basis.IDENTITY.scaled(Vector3(bush_scale, bush_scale, bush_scale)), bush_position))
		bush_index += 1
	var bush_instance := MultiMeshInstance3D.new()
	bush_instance.name = "NativeShrubs"
	bush_instance.multimesh = bushes
	parent.add_child(bush_instance)


func _create_blacksmith() -> void:
	blacksmith = Node3D.new()
	blacksmith.name = "Ferreiro"
	blacksmith.position = Vector3(-5.0 * WORLD_SCALE, 0.5, 0)
	blacksmith.add_to_group("blacksmith")
	$World.add_child(blacksmith)

	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.55
	body_mesh.height = 2.0
	body.mesh = body_mesh
	body.position.y = 1.0
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.54, 0.29, 0.13)
	body.material_override = body_material
	blacksmith.add_child(body)

	var anvil := MeshInstance3D.new()
	var anvil_mesh := BoxMesh.new()
	anvil_mesh.size = Vector3(1.7, 0.7, 1.0)
	anvil.mesh = anvil_mesh
	anvil.position = Vector3(1.4, 0.65, 0)
	var iron_material := StandardMaterial3D.new()
	iron_material.albedo_color = Color(0.22, 0.24, 0.25)
	anvil.material_override = iron_material
	blacksmith.add_child(anvil)

	var label := Label3D.new()
	label.text = "FERREIRO"
	label.position = Vector3(0, 3.0, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 38
	label.modulate = Color(1.0, 0.82, 0.32)
	blacksmith.add_child(label)

	var blocker := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.6
	capsule.height = 2.0
	collision.shape = capsule
	collision.position.y = 1.0
	blocker.add_child(collision)
	blacksmith.add_child(blocker)


func _spawn_region_enemies() -> void:
	for region_index in range(GameData.REGIONS.size()):
		var region: Dictionary = GameData.REGIONS[region_index]
		var level_range: Vector2i = region["levels"]
		var region_center_z := MAP_HALF_SIZE - REGION_DEPTH * (float(region_index) + 0.5)
		var positions := [
			Vector3(-48 * WORLD_SCALE, 2, region_center_z + 8 * WORLD_SCALE),
			Vector3(-24 * WORLD_SCALE, 2, region_center_z + 8 * WORLD_SCALE),
			Vector3(0, 2, region_center_z + 8 * WORLD_SCALE),
			Vector3(24 * WORLD_SCALE, 2, region_center_z + 8 * WORLD_SCALE),
			Vector3(48 * WORLD_SCALE, 2, region_center_z + 8 * WORLD_SCALE),
			Vector3(-60 * WORLD_SCALE, 2, region_center_z - 8 * WORLD_SCALE),
			Vector3(0, 2, region_center_z - 8 * WORLD_SCALE),
			Vector3(60 * WORLD_SCALE, 2, region_center_z - 8 * WORLD_SCALE),
			Vector3(-76 * WORLD_SCALE, 2, region_center_z - 15 * WORLD_SCALE),
			Vector3(76 * WORLD_SCALE, 2, region_center_z - 15 * WORLD_SCALE),
		]
		for mob_index in range(10):
			var rank := "Comum"
			var mob_name: String
			var enemy_level := randi_range(level_range.x, level_range.y)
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

			_spawn_mob(region_index, mob_name, rank, enemy_level, positions[mob_index])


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
		var spawn_offset := Vector3(randf_range(-6.0, 6.0), 2.0, randf_range(-6.0, 6.0)) * Vector3(WORLD_SCALE, 1.0, WORLD_SCALE)
		_spawn_mob(region_index, mob_name, "Comum", int(region["levels"].y), origin + spawn_offset)
	if rank == "Chefe" and get_tree().get_nodes_in_group("enemies").size() < 80:
		var subboss_name: String = region["subbosses"].pick_random()
		_spawn_mob(region_index, subboss_name, "Subchefe", int(region["levels"].y), origin + Vector3(7 * WORLD_SCALE, 2, 0))
