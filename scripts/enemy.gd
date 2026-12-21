extends CharacterBody3D

@export var move_speed := 3.2
@export var maximum_health := 60
@export var attack_damage := 8
@export var detection_range := 12.0
@export var attack_range := 1.8
@export var display_name := "Criatura"
@export var rank := "Comum"
@export var enemy_level := 1
@export var region_index := 0

var health := maximum_health
var player: CharacterBody3D
var attack_cooldown := 0.0
var summon_cooldown := 0.0
var health_bar_root: Node3D
var health_bar_fill: MeshInstance3D
var health_bar_fill_mesh: BoxMesh
var health_bar_fill_material: StandardMaterial3D
var is_targeted := false


func _enter_tree() -> void:
	add_to_group("enemies")


func _ready() -> void:
	health = maximum_health
	var label := Label3D.new()
	label.name = "HealthLabel"
	label.position = Vector3(0.0, 2.0, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "%s Nv.%d" % [display_name, enemy_level]
	label.font_size = 18
	add_child(label)
	var material := $Body.get_active_material(0).duplicate() as StandardMaterial3D
	match rank:
		"Subchefe":
			material.albedo_color = Color(0.78, 0.46, 0.13)
			scale = Vector3.ONE * 1.2
		"Chefe":
			material.albedo_color = Color(0.75, 0.12, 0.16)
			scale = Vector3.ONE * 1.6
	$Body.material_override = material
	_create_health_bar()
	player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	summon_cooldown = 18.0 if rank == "Subchefe" else 30.0


func _create_health_bar() -> void:
	health_bar_root = Node3D.new()
	health_bar_root.name = "TargetHealthBar"
	health_bar_root.position = Vector3(0.0, 2.65, 0.0)
	health_bar_root.visible = false
	add_child(health_bar_root)

	var background := MeshInstance3D.new()
	var background_mesh := BoxMesh.new()
	background_mesh.size = Vector3(1.7, 0.16, 0.04)
	background.mesh = background_mesh
	var background_material := StandardMaterial3D.new()
	background_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	background_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	background_material.albedo_color = Color(0.04, 0.035, 0.035)
	background.material_override = background_material
	health_bar_root.add_child(background)

	health_bar_fill = MeshInstance3D.new()
	health_bar_fill_mesh = BoxMesh.new()
	health_bar_fill_mesh.size = Vector3(1.62, 0.09, 0.06)
	health_bar_fill.mesh = health_bar_fill_mesh
	health_bar_fill_material = StandardMaterial3D.new()
	health_bar_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	health_bar_fill_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	health_bar_fill.material_override = health_bar_fill_material
	health_bar_root.add_child(health_bar_fill)
	_update_health_bar()


func _update_health_bar() -> void:
	if not is_instance_valid(health_bar_fill):
		return
	var fraction := clampf(float(health) / float(maximum_health), 0.0, 1.0)
	var fill_width := 1.62 * fraction
	var fill_size := health_bar_fill_mesh.size
	fill_size.x = maxf(fill_width, 0.001)
	health_bar_fill_mesh.size = fill_size
	health_bar_fill.position.x = -(1.62 - fill_width) * 0.5
	health_bar_fill_material.albedo_color = Color(0.9, 0.16, 0.12).lerp(Color(0.18, 0.85, 0.28), fraction)


func set_targeted(targeted: bool) -> void:
	is_targeted = targeted
	if is_instance_valid(health_bar_root):
		health_bar_root.visible = targeted
	_update_health_bar()


func _physics_process(delta: float) -> void:
	if global_position.y < -10.0:
		queue_free()
		return

	attack_cooldown = maxf(attack_cooldown - delta, 0.0)
	summon_cooldown = maxf(summon_cooldown - delta, 0.0)

	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -1.0

	if not is_instance_valid(player) or not player.visible:
		player = get_tree().get_first_node_in_group("player") as CharacterBody3D
		if not is_instance_valid(player) or not player.visible:
			velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
			move_and_slide()
			return

	if player == null:
		return

	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()

	if rank != "Comum" and distance <= detection_range + 6.0 and summon_cooldown <= 0.0:
		var main_node := get_tree().get_first_node_in_group("main")
		if is_instance_valid(main_node) and main_node.has_method("summon_mobs"):
			main_node.summon_mobs(region_index, rank, global_position)
		summon_cooldown = 30.0 if rank == "Subchefe" else 40.0

	if distance <= detection_range:
		var direction := to_player.normalized()
		if distance > attack_range:
			velocity.x = move_toward(velocity.x, direction.x * move_speed, 8.0 * delta)
			velocity.z = move_toward(velocity.z, direction.z * move_speed, 8.0 * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if attack_cooldown <= 0.0 and player.has_method("take_damage"):
				attack_cooldown = 1.2
				player.take_damage(attack_damage)

		if direction.length_squared() > 0.01:
			rotation.y = rotate_toward(rotation.y, atan2(direction.x, direction.z), 8.0 * delta)

	move_and_slide()


func take_damage(amount: int) -> void:
	health = maxi(health - amount, 0)
	_update_health_bar()
	if health == 0:
		if is_instance_valid(player) and player.has_method("clear_targeted_enemy"):
			player.clear_targeted_enemy(self)
		set_targeted(false)
		if is_instance_valid(player) and player.has_method("reward_kill"):
			player.reward_kill(enemy_level, rank, region_index, global_position)
		var main_node := get_tree().get_first_node_in_group("main")
		if is_instance_valid(main_node) and main_node.has_method("schedule_mob_respawn"):
			main_node.schedule_mob_respawn(region_index, display_name, rank, enemy_level, global_position)
		set_physics_process(false)
		collision_layer = 0
		collision_mask = 0
		var death_tween := create_tween()
		death_tween.tween_property(self, "scale", Vector3(0.1, 0.1, 0.1), 0.2)
		death_tween.tween_callback(queue_free)
