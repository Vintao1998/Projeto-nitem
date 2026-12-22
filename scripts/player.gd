extends CharacterBody3D

signal health_changed(current: int, maximum: int)
signal state_changed
signal notice(text: String)

const GameData = preload("res://scripts/game_data.gd")
const MapData = preload("res://scripts/map_data.gd")
const CharacterAnimator = preload("res://scripts/character_animator.gd")
const ItemData = preload("res://scripts/item_data.gd")
const MAX_SPEED_BONUS := 250.0
const BASE_ATTACK_COOLDOWN := 0.45
const STORAGE_SLOT_LIMIT := 45
const PLAY_TIME_PATH := "user://play_time.cfg"

@export var speed := 7.0
@export var acceleration := 14.0
@export var skill_damage := 30
var maximum_health := 150

var health := maximum_health
var attack_cooldown := 0.0
var skill_cooldown := 0.0
var base_speed := 7.0
var movement_speed_bonus := 50.0
var attack_speed_bonus := 50.0
var temporary_movement_speed_bonus := 0.0
var temporary_attack_speed_bonus := 0.0
var movement_bonus_time := 0.0
var attack_bonus_time := 0.0
var targeted_enemy: Node3D
var character_name := "Aventureiro"
var current_class := "Guerreiro"
var doctrine_index := 0
var weapon_style_index := 0
var shared_skill_slots := [0, 1, 2]
var level := 1
var experience := 0
var status_points := 0
var attributes := {"Força": 5, "Vitalidade": 5, "Defesa": 5, "Inteligência": 5}
var attribute_bonuses := {"Força": 0, "Vitalidade": 0, "Defesa": 0, "Inteligência": 0}
var mana := 100
var maximum_mana := 150
var stamina := 100
var maximum_stamina := 100
var buff_time := 0.0
var buff_attack_bonus := 0
var buff_defense_bonus := 0
var mana_regen_accumulator := 0.0
var health_regen_timer := 0.0
var health_regen_fraction := 0.0
var play_time_seconds := 0.0
var play_time_save_timer := 0.0
var app_active := true
var play_time_loaded := false
var camera_yaw := 0.0
var camera_pitch := 0.0
var camera_distance := 12.806
var inventory := {
	"gold": 500,
	"powder": 10,
	"protection_scroll": 1,
	"shared_change_scroll": 1,
	"materials": {
		"Lasca de Ferro": 8,
		"Minério Bruto": 0,
		"Fragmento de Bronze": 0,
		"Minério Refinado": 0,
		"Liga do Abismo": 0,
		"Resina Espessa": 0,
		"Couro Curtido": 0,
		"Escama Rígida": 0,
		"Pó de Brasa": 0,
		"Coral Petrificado": 0,
		"Núcleo de Casca": 0,
		"Presa de Matilha": 0,
		"Selo da Serra": 0,
		"Essência Sombria": 0,
		"Garra Soberana": 0,
	},
	"has_weapon": true,
	"refine_level": 0,
	"potions": 3,
	"mana_potions": 2,
	"stamina_potions": 2,
	"movement_potions": 1,
	"attack_potions": 1,
}
var quick_slot_items := ["empty", "empty", "empty", "empty", "empty"]
var storage_items: Array[Dictionary] = []
var skill_cooldowns := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var mobile_input := Vector2.ZERO
var respawn_position := Vector3.ZERO

@onready var camera_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera3D
@onready var sword: Node3D = $Sword
var skill_effect: MeshInstance3D
var animator := CharacterAnimator.new()
var weapon_grips: Dictionary = {}


func _enter_tree() -> void:
	add_to_group("player")


func _ready() -> void:
	_load_play_time()
	_mount_weapons()
	_update_body_visual()
	_update_weapon_visual()
	_update_maximum_resources()
	health = maximum_health
	mana = maximum_mana
	_initialize_storage()
	_update_movement_speed()
	_update_camera_distance()
	skill_effect = MeshInstance3D.new()
	skill_effect.name = "SkillEffect"
	var effect_mesh := SphereMesh.new()
	effect_mesh.radius = 1.0
	effect_mesh.height = 2.0
	skill_effect.mesh = effect_mesh
	var effect_material := StandardMaterial3D.new()
	effect_material.albedo_color = Color(0.2, 0.8, 1.0, 0.35)
	effect_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	effect_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	effect_material.emission_enabled = true
	effect_material.emission = Color(0.1, 0.55, 1.0)
	skill_effect.material_override = effect_material
	skill_effect.position.y = 0.15
	skill_effect.scale = Vector3.ZERO
	add_child(skill_effect)
	respawn_position = global_position
	health_changed.emit(health, maximum_health)
	state_changed.emit()


func _process(delta: float) -> void:
	if not app_active:
		return
	play_time_seconds += delta
	play_time_save_timer += delta
	if play_time_save_timer >= 30.0:
		_save_play_time()
		play_time_save_timer = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		app_active = false
		_save_play_time()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		app_active = true
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_play_time()


func _exit_tree() -> void:
	_save_play_time()


func _load_play_time() -> void:
	var config := ConfigFile.new()
	var error := config.load(PLAY_TIME_PATH)
	if error == ERR_FILE_NOT_FOUND:
		play_time_loaded = true
		return
	if error != OK:
		push_error("Não foi possível carregar o tempo de jogo: %s" % error_string(error))
		return
	play_time_seconds = maxf(float(config.get_value("player", "seconds", 0.0)), 0.0)
	play_time_loaded = true


func _save_play_time() -> void:
	if not play_time_loaded:
		return
	var config := ConfigFile.new()
	config.set_value("player", "seconds", play_time_seconds)
	var error := config.save(PLAY_TIME_PATH)
	if error != OK:
		push_error("Não foi possível salvar o tempo de jogo: %s" % error_string(error))
		notice.emit("Não foi possível salvar o tempo de jogo.")


func get_play_time_text() -> String:
	var seconds := int(play_time_seconds)
	return "%dd %02dh %02dmin" % [seconds / 86400, (seconds / 3600) % 24, (seconds / 60) % 60]


func get_skill_names() -> Array[String]:
	return GameData.get_skill_names(current_class, doctrine_index, shared_skill_slots)


func _initialize_storage() -> void:
	var starting_items := [
		["health", "Poção de Vida", int(inventory["potions"])],
		["mana", "Poção de Mana", int(inventory["mana_potions"])],
		["stamina", "Poção de Fôlego", int(inventory["stamina_potions"])],
		["movement", "Poção de Velocidade", int(inventory["movement_potions"])],
		["attack", "Elixir de Ataque", int(inventory["attack_potions"])],
		["powder", "Pó de Forja", int(inventory["powder"])],
		["protection_scroll", "Pergaminho de Proteção", int(inventory["protection_scroll"])],
		["shared_change_scroll", "Pergaminho de Troca", int(inventory["shared_change_scroll"])],
	]
	for item in starting_items:
		if int(item[2]) > 0:
			_store_item(str(item[0]), str(item[1]), int(item[2]))
	for material_name in inventory["materials"]:
		var count: int = inventory["materials"][material_name]
		if count > 0:
			_store_item("material", material_name, count)
	if inventory["has_weapon"]:
		_store_item("weapon", ItemData.item_name(ItemData.DEFAULT_WEAPON, int(inventory["refine_level"])), 1, int(inventory["refine_level"]))


func _can_store_item(item_kind: String, item_name: String, item_refine_level := 0) -> bool:
	for stack in storage_items:
		if stack["kind"] == item_kind and stack["name"] == item_name and int(stack["refine_level"]) == item_refine_level:
			return true
	return get_storage_slots_used() + ItemData.slot_cells(item_kind) <= STORAGE_SLOT_LIMIT


# Equipamentos como a espada ocupam mais de um espaço (2, na vertical).
func get_storage_slots_used() -> int:
	var used := 0
	for stack in storage_items:
		used += ItemData.slot_cells(str(stack["kind"]))
	return used


func _store_item(item_kind: String, item_name: String, amount: int, item_refine_level := 0) -> bool:
	if amount <= 0:
		return true
	for stack in storage_items:
		if stack["kind"] == item_kind and stack["name"] == item_name and int(stack["refine_level"]) == item_refine_level:
			stack["amount"] = int(stack["amount"]) + amount
			return true
	if get_storage_slots_used() + ItemData.slot_cells(item_kind) > STORAGE_SLOT_LIMIT:
		return false
	storage_items.append({
		"kind": item_kind,
		"name": item_name,
		"amount": amount,
		"refine_level": item_refine_level,
	})
	return true


func _remove_storage_item(item_kind: String, amount: int, item_name := "") -> void:
	var remaining := amount
	for index in range(storage_items.size() - 1, -1, -1):
		var stack: Dictionary = storage_items[index]
		if stack["kind"] != item_kind or (not item_name.is_empty() and stack["name"] != item_name):
			continue
		var removed := mini(remaining, int(stack["amount"]))
		stack["amount"] = int(stack["amount"]) - removed
		remaining -= removed
		if int(stack["amount"]) <= 0:
			storage_items.remove_at(index)
		if remaining <= 0:
			return


func _storage_name_for_kind(item_kind: String) -> String:
	match item_kind:
		"health":
			return "Poção de Vida"
		"mana":
			return "Poção de Mana"
		"stamina":
			return "Poção de Fôlego"
		"movement":
			return "Poção de Velocidade"
		"attack":
			return "Elixir de Ataque"
	return ""


func _update_weapon_storage() -> void:
	_remove_storage_item("weapon", 1)
	if inventory["has_weapon"]:
		_store_item("weapon", ItemData.item_name(ItemData.DEFAULT_WEAPON, int(inventory["refine_level"])), 1, int(inventory["refine_level"]))


func get_attribute_total(attribute: String) -> int:
	return int(attributes[attribute]) + int(attribute_bonuses[attribute])


func _update_maximum_resources() -> void:
	maximum_health = maxi(1, get_attribute_total("Vitalidade") * 30)
	maximum_mana = maxi(1, get_attribute_total("Inteligência") * 30)
	health = mini(health, maximum_health)
	mana = mini(mana, maximum_mana)


func get_attack_range() -> Vector2i:
	var strength := get_attribute_total("Força")
	var bonus := buff_attack_bonus
	if current_class == "Guerreiro" and weapon_style_index == 1:
		bonus += 8
	elif current_class == "Ninja" and weapon_style_index == 1:
		bonus -= 5
	var weapon := get_weapon_attack_bonus()
	return Vector2i(maxi(1, strength * 5 + bonus + weapon.x), maxi(1, strength * 7 + bonus + weapon.y))


func get_defense() -> int:
	return get_attribute_total("Defesa") * 2


func get_evasion() -> float:
	return float(get_attribute_total("Defesa")) * 0.4


func get_physical_resistance() -> float:
	return clampf(get_evasion() * 0.5, 0.0, 100.0)


func get_magic_protection() -> float:
	return clampf(float(get_attribute_total("Inteligência")), 0.0, 100.0)


func get_health_regen_percent() -> float:
	return float(get_attribute_total("Vitalidade")) * 0.3


func allocate_stat(attribute: String) -> void:
	if status_points <= 0 or not attributes.has(attribute):
		return
	attributes[attribute] += 1
	status_points -= 1
	_update_maximum_resources()
	if attribute == "Vitalidade":
		health = mini(health + 30, maximum_health)
	elif attribute == "Inteligência":
		mana = mini(mana + 30, maximum_mana)
	elif attribute == "Defesa":
		_update_movement_speed()
	state_changed.emit()
	health_changed.emit(health, maximum_health)


func use_potion() -> String:
	if int(inventory["potions"]) <= 0:
		return "Você não tem poções."
	if health >= maximum_health and mana >= maximum_mana:
		return "Vida e mana já estão cheias."
	inventory["potions"] -= 1
	_remove_storage_item("health", 1)
	health = mini(health + 50, maximum_health)
	mana = mini(mana + 35, maximum_mana)
	health_changed.emit(health, maximum_health)
	state_changed.emit()
	return "Poção usada: +50 HP e +35 MP."


func _update_body_visual() -> void:
	var is_warrior := current_class == "Guerreiro"
	var is_ninja := current_class == "Ninja"
	var is_warlock := current_class == "Bruxo"
	var is_mage := current_class == "Mago"
	$Model.visible = is_warrior
	$NinjaModel.visible = is_ninja
	$BruxoModel.visible = is_warlock
	$MagoModel.visible = is_mage
	$Body.visible = not (is_warrior or is_ninja or is_warlock or is_mage)
	animator.reset()
	if is_ninja:
		animator.setup($NinjaModel, CharacterAnimator.NINJA)
	elif is_warlock:
		animator.setup($BruxoModel, CharacterAnimator.BRUXO)
	elif is_mage:
		animator.setup($MagoModel, CharacterAnimator.MAGO)
	else:
		animator.animation_player = null


# Rotação do cabo em relação ao osso da mão direita (rig Mixamo).
const HAND_GRIP_ROTATION := Vector3(-125.0, 0.0, 0.0)
# O modelo estático do Guerreiro não tem osso: a espada fica fixa na mão direita.
const STATIC_GRIP_ROTATION := Vector3(-25.0, 0.0, 0.0)


func _mount_weapons() -> void:
	var weapon_id := ItemData.DEFAULT_WEAPON
	var warrior_grip := ItemData.create_model(weapon_id)
	warrior_grip.rotation_degrees = STATIC_GRIP_ROTATION
	sword.add_child(warrior_grip)
	weapon_grips["Guerreiro"] = warrior_grip
	for entry in [["Ninja", $NinjaModel], ["Bruxo", $BruxoModel]]:
		var skeleton := (entry[1] as Node).find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton == null:
			continue
		var attachment := BoneAttachment3D.new()
		attachment.name = "RightHandWeapon"
		attachment.bone_name = "mixamorig_RightHand"
		skeleton.add_child(attachment)
		var grip := ItemData.create_model(weapon_id)
		grip.rotation_degrees = HAND_GRIP_ROTATION
		attachment.add_child(grip)
		weapon_grips[entry[0]] = grip


func is_weapon_active() -> bool:
	return inventory["has_weapon"] and ItemData.can_equip(ItemData.DEFAULT_WEAPON, current_class)


func get_weapon_attack_bonus() -> Vector2i:
	if not is_weapon_active():
		return Vector2i.ZERO
	return ItemData.get_item(ItemData.DEFAULT_WEAPON)["attack"]


func get_weapon_magic_attack() -> Vector2i:
	if not is_weapon_active():
		return Vector2i.ZERO
	return ItemData.get_item(ItemData.DEFAULT_WEAPON)["magic_attack"]


func _update_weapon_visual() -> void:
	var refine_level: int = inventory["refine_level"]
	for class_key in weapon_grips:
		var grip := weapon_grips[class_key] as Node3D
		var shown: bool = is_weapon_active() and current_class == class_key
		if class_key == "Ninja" and weapon_style_index == 1:
			shown = false
		if class_key == "Guerreiro":
			sword.visible = shown
		grip.visible = shown
		_apply_refine_glow(grip, refine_level)


func _apply_refine_glow(root: Node, refine_level: int) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if not mesh_instance.has_meta("base_material"):
			mesh_instance.set_meta("base_material", mesh_instance.get_active_material(0))
		var material := (mesh_instance.get_meta("base_material") as Material).duplicate() as StandardMaterial3D
		material.emission_enabled = refine_level >= 5
		if refine_level >= 8:
			material.emission = Color(0.35, 0.8, 1.0) if refine_level < 10 else Color(1.0, 0.58, 0.12)
			material.emission_energy_multiplier = 1.5 + float(refine_level - 8) * 1.25
		elif refine_level >= 5:
			material.emission = Color(0.45, 0.67, 1.0)
			material.emission_energy_multiplier = 0.55
		mesh_instance.set_surface_override_material(0, material)


func get_refine_materials(level_to_refine: int) -> Array[String]:
	var region: Dictionary = GameData.REGIONS[MapData.get_region_index(global_position)]
	if level_to_refine <= 3:
		return [region["common_material"]]
	if level_to_refine <= 6:
		return [region["common_material"], region["intermediate_material"]]
	return [region["intermediate_material"], region["rare_material"]]


func _physics_process(delta: float) -> void:
	if global_position.y < -10.0:
		global_position = respawn_position
		velocity = Vector3.ZERO

	attack_cooldown = maxf(attack_cooldown - delta, 0.0)
	for slot in range(skill_cooldowns.size()):
		skill_cooldowns[slot] = maxf(skill_cooldowns[slot] - delta, 0.0)
	skill_cooldown = skill_cooldowns[0]
	mana_regen_accumulator += delta
	if mana_regen_accumulator >= 0.5:
		mana = mini(mana + int(mana_regen_accumulator * 2.0), maximum_mana)
		stamina = mini(stamina + int(mana_regen_accumulator * 4.0), maximum_stamina)
		mana_regen_accumulator = 0.0
	health_regen_timer += delta
	while health_regen_timer >= 3.0:
		health_regen_timer -= 3.0
		if health < maximum_health:
			health_regen_fraction += maximum_health * get_health_regen_percent() / 100.0
			var recovered := int(health_regen_fraction)
			health_regen_fraction -= recovered
			if recovered > 0:
				health = mini(health + recovered, maximum_health)
				health_changed.emit(health, maximum_health)
		else:
			health_regen_fraction = 0.0
	var speed_bonus_changed := false
	if movement_bonus_time > 0.0:
		movement_bonus_time = maxf(movement_bonus_time - delta, 0.0)
		if movement_bonus_time == 0.0:
			temporary_movement_speed_bonus = 0.0
			speed_bonus_changed = true
	if attack_bonus_time > 0.0:
		attack_bonus_time = maxf(attack_bonus_time - delta, 0.0)
		if attack_bonus_time == 0.0:
			temporary_attack_speed_bonus = 0.0
			speed_bonus_changed = true
	if speed_bonus_changed:
		_update_movement_speed()
		state_changed.emit()
	if buff_time > 0.0:
		buff_time = maxf(buff_time - delta, 0.0)
		if buff_time == 0.0:
			buff_attack_bonus = 0
			buff_defense_bonus = 0
			state_changed.emit()

	# The camera follows position but must not inherit the character's yaw.
	camera_rig.global_basis = Basis.from_euler(Vector3(camera_pitch, camera_yaw, 0.0))

	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -1.0

	var keyboard_input := Vector2(
		Input.get_axis("ui_left", "ui_right"),
		Input.get_axis("ui_up", "ui_down")
	)
	if Input.is_physical_key_pressed(KEY_A):
		keyboard_input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		keyboard_input.x += 1.0
	if Input.is_physical_key_pressed(KEY_W):
		keyboard_input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		keyboard_input.y += 1.0

	var move_input := (keyboard_input + mobile_input).limit_length(1.0)
	var input_direction := Vector3(move_input.x, 0.0, move_input.y)
	var direction := Basis(Vector3.UP, camera_yaw) * input_direction
	direction.y = 0.0
	direction = direction.normalized()

	var target_velocity := direction * speed
	velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)

	if direction.length_squared() > 0.01:
		var target_angle := atan2(direction.x, direction.z)
		rotation.y = rotate_toward(rotation.y, target_angle, 10.0 * delta)

	move_and_slide()
	if animator.is_ready():
		animator.update(delta, Vector2(velocity.x, velocity.z).length())

	camera_rig.global_position = camera_rig.global_position.lerp(global_position, 10.0 * delta)

	if Input.is_physical_key_pressed(KEY_J):
		perform_attack()
	if Input.is_physical_key_pressed(KEY_K):
		perform_skill()


func set_mobile_input(value: Vector2) -> void:
	mobile_input = value.limit_length(1.0)


func rotate_camera(drag_delta: Vector2) -> void:
	camera_yaw -= drag_delta.x * 0.006
	camera_pitch = clampf(camera_pitch + drag_delta.y * 0.004, deg_to_rad(-12.0), deg_to_rad(38.0))


func zoom_camera(distance_delta: float) -> void:
	camera_distance = clampf(camera_distance + distance_delta, 7.0, 25.0)
	_update_camera_distance()


func set_speed_bonuses(movement_bonus: float, attack_bonus: float) -> void:
	movement_speed_bonus = clampf(movement_bonus, 0.0, MAX_SPEED_BONUS)
	attack_speed_bonus = clampf(attack_bonus, 0.0, MAX_SPEED_BONUS)
	_update_movement_speed()
	state_changed.emit()


func get_total_movement_speed_bonus() -> float:
	return minf(movement_speed_bonus + temporary_movement_speed_bonus + get_attribute_total("Defesa") * 2.0, MAX_SPEED_BONUS)


func get_total_attack_speed_bonus() -> float:
	return minf(attack_speed_bonus + temporary_attack_speed_bonus, MAX_SPEED_BONUS)


func apply_temporary_speed_bonuses(movement_bonus: float, attack_bonus: float, duration: float) -> void:
	if movement_bonus > 0.0:
		temporary_movement_speed_bonus = maxf(temporary_movement_speed_bonus, movement_bonus)
		movement_bonus_time = maxf(movement_bonus_time, duration)
	if attack_bonus > 0.0:
		temporary_attack_speed_bonus = maxf(temporary_attack_speed_bonus, attack_bonus)
		attack_bonus_time = maxf(attack_bonus_time, duration)
	_update_movement_speed()
	state_changed.emit()


func _update_movement_speed() -> void:
	speed = base_speed * (1.0 + get_total_movement_speed_bonus() / 100.0)


func _set_targeted_enemy(enemy: Node3D) -> void:
	if is_instance_valid(targeted_enemy) and targeted_enemy != enemy and targeted_enemy.has_method("set_targeted"):
		targeted_enemy.set_targeted(false)
	targeted_enemy = enemy
	if is_instance_valid(targeted_enemy) and targeted_enemy.has_method("set_targeted"):
		targeted_enemy.set_targeted(true)


func clear_targeted_enemy(enemy: Node3D) -> void:
	if targeted_enemy == enemy:
		targeted_enemy = null


func _update_camera_distance() -> void:
	camera.position = Vector3(0.0, camera_distance * 0.6247, camera_distance * 0.7809)


func use_quick_slot(slot: int) -> String:
	if slot < 0 or slot >= quick_slot_items.size():
		return "Espaço rápido inválido."
	return use_consumable_type(quick_slot_items[slot])


func use_consumable_type(item_type: String) -> String:
	match item_type:
		"health":
			if int(inventory["potions"]) <= 0:
				return "Sem poção de vida."
			inventory["potions"] -= 1
			_remove_storage_item("health", 1)
			health = mini(health + 50, maximum_health)
			health_changed.emit(health, maximum_health)
			state_changed.emit()
			return "Poção de vida usada."
		"mana":
			if int(inventory["mana_potions"]) <= 0:
				return "Sem poção de mana."
			inventory["mana_potions"] -= 1
			_remove_storage_item("mana", 1)
			mana = mini(mana + 50, maximum_mana)
			state_changed.emit()
			return "Poção de mana usada."
		"stamina":
			if int(inventory["stamina_potions"]) <= 0:
				return "Sem poção de fôlego."
			inventory["stamina_potions"] -= 1
			_remove_storage_item("stamina", 1)
			stamina = mini(stamina + 60, maximum_stamina)
			state_changed.emit()
			return "Poção de fôlego usada."
		"movement":
			if int(inventory["movement_potions"]) <= 0:
				return "Sem poção de velocidade."
			inventory["movement_potions"] -= 1
			_remove_storage_item("movement", 1)
			apply_temporary_speed_bonuses(25.0, 0.0, 30.0)
			return "Velocidade de movimento +25% por 30s."
		"attack":
			if int(inventory["attack_potions"]) <= 0:
				return "Sem elixir de ataque."
			inventory["attack_potions"] -= 1
			_remove_storage_item("attack", 1)
			apply_temporary_speed_bonuses(0.0, 25.0, 30.0)
			return "Velocidade de ataque +25% por 30s."
	return "Este espaço rápido está vazio."


func set_quick_slot(slot: int, item_type: String) -> void:
	if slot < 0 or slot >= quick_slot_items.size():
		return
	if item_type not in ["health", "mana", "stamina", "movement", "attack", "empty"]:
		return
	quick_slot_items[slot] = item_type
	state_changed.emit()


func collect_world_drop(item_kind: String, item_name: String, amount: int, item_refine_level: int, drop_position: Vector3) -> bool:
	if global_position.distance_to(drop_position) > 4.5:
		notice.emit("Aproxime-se para coletar o item.")
		return false
	if item_kind == "weapon" and inventory["has_weapon"]:
		item_kind = "powder"
		item_name = "Pó de Forja"
		item_refine_level = 0
		amount = maxi(amount, 1)
	if not _can_store_item(item_kind, item_name, item_refine_level):
		notice.emit("Armazenamento cheio. Libere um espaço.")
		return false
	match item_kind:
		"gold":
			inventory["gold"] += amount
		"material":
			inventory["materials"][item_name] = int(inventory["materials"].get(item_name, 0)) + amount
		"health":
			inventory["potions"] += amount
		"mana":
			inventory["mana_potions"] += amount
		"stamina":
			inventory["stamina_potions"] += amount
		"movement":
			inventory["movement_potions"] += amount
		"attack":
			inventory["attack_potions"] += amount
		"powder":
			inventory["powder"] += amount
		"protection_scroll":
			inventory["protection_scroll"] += amount
		"shared_change_scroll":
			inventory["shared_change_scroll"] += amount
		"weapon":
			inventory["has_weapon"] = true
			inventory["refine_level"] = item_refine_level
			_update_weapon_visual()
		_:
			push_error("Tipo de item drop desconhecido: %s" % item_kind)
			return false
	if not _store_item(item_kind, item_name, amount, item_refine_level):
		push_error("Falha ao armazenar item após validar espaço: %s" % item_name)
		return false
	state_changed.emit()
	notice.emit("%s × %d coletado." % [item_name, amount])
	return true


func perform_attack() -> void:
	if attack_cooldown > 0.0:
		return
	var attack_speed_multiplier := 1.0 + get_total_attack_speed_bonus() / 100.0
	attack_cooldown = BASE_ATTACK_COOLDOWN / attack_speed_multiplier

	var tween := create_tween()
	tween.tween_property(sword, "rotation:y", deg_to_rad(100.0), 0.12 / attack_speed_multiplier)
	tween.tween_property(sword, "rotation:y", 0.0, 0.22 / attack_speed_multiplier)

	if animator.is_ready():
		animator.play_attack(weapon_style_index == 1, attack_speed_multiplier)

	var attack_range := 3.2
	var attack_values := get_attack_range()
	var current_attack_damage := randi_range(attack_values.x, attack_values.y)
	if current_class == "Guerreiro" and weapon_style_index == 1:
		attack_range = 3.8
	elif current_class == "Ninja" and weapon_style_index == 1:
		attack_range = 12.0
	elif current_class == "Ninja":
		attack_range = 2.6
	elif current_class == "Mago":
		attack_range = 4.5
	var target := _closest_enemy(attack_range)
	if target:
		_set_targeted_enemy(target)
		_face_target(target)
		target.take_damage(current_attack_damage)
		stamina = maxi(stamina - 2, 0)
		state_changed.emit()
	else:
		_set_targeted_enemy(null)


func perform_skill() -> void:
	use_skill(0)


func use_skill(slot: int) -> void:
	if slot < 0 or slot >= skill_cooldowns.size() or skill_cooldowns[slot] > 0.0:
		return
	if mana < 10:
		notice.emit("Mana insuficiente.")
		return

	var skill_names := GameData.get_skill_names(current_class, doctrine_index, shared_skill_slots)
	var skill_name: String = skill_names[slot]
	mana -= 10
	skill_cooldowns[slot] = 20.0 if skill_name in ["Fúria Agressiva", "Golpe da Nuca"] else 8.0 if _is_buff_skill(skill_name) else 5.0
	skill_cooldown = skill_cooldowns[0]
	skill_effect.scale = Vector3(0.15, 0.15, 0.15)
	skill_effect.visible = true
	var effect_tween := create_tween()
	effect_tween.tween_property(skill_effect, "scale", Vector3(5.0, 0.55, 5.0), 0.3)
	effect_tween.tween_callback(func() -> void:
		skill_effect.visible = false
		skill_effect.scale = Vector3.ZERO
	)

	if _is_heal_skill(skill_name):
		health = mini(health + 35, maximum_health)
		health_changed.emit(health, maximum_health)
		notice.emit("%s restaurou vida." % skill_name)
	elif _is_buff_skill(skill_name):
		var duration := 20.0 if skill_name in ["Fúria Agressiva", "Golpe da Nuca"] else 12.0
		buff_time = duration
		buff_attack_bonus = 22 if duration >= 20.0 else 12
		buff_defense_bonus = 30 if "Defesa" in skill_name or "Escudo" in skill_name or "Geada" in skill_name or "Negra" in skill_name else 0
		var movement_bonus := 30.0 if skill_name in ["Fúria Agressiva", "Manto de Névoa", "Passo Fantasma", "Vento Cortante", "Olho da Mata"] else 0.0
		var attack_bonus := 30.0 if skill_name in ["Fúria Agressiva", "Lâmina Oculta", "Rajada de Precisão", "Aljava Envenenada"] else 0.0
		if movement_bonus > 0.0 or attack_bonus > 0.0:
			apply_temporary_speed_bonuses(movement_bonus, attack_bonus, duration)
		notice.emit("%s ativo por %ds." % [skill_name, int(duration)])
	else:
		var damage := skill_damage + level * 2
		if current_class in ["Mago", "Bruxo"]:
			var weapon_magic := get_weapon_magic_attack()
			damage += randi_range(weapon_magic.x, weapon_magic.y)
			damage = int(round(damage * (1.0 + get_attribute_total("Inteligência") / 100.0)))
		var radius := 8.0 if current_class == "Ninja" and "Flecha" in skill_name else 5.0
		var closest_hit: Node3D
		var closest_hit_distance := radius
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy):
				continue
			var enemy_distance := _flat_distance_to(enemy)
			if enemy_distance > radius:
				continue
			enemy.take_damage(damage)
			if int(enemy.get("health")) > 0 and enemy_distance < closest_hit_distance:
				closest_hit = enemy
				closest_hit_distance = enemy_distance
		_set_targeted_enemy(closest_hit)
		notice.emit("%s lançado!" % skill_name)
	state_changed.emit()


func _is_buff_skill(skill_name: String) -> bool:
	return "Aura" in skill_name or "Manto" in skill_name or "Fúria" in skill_name or "Olho" in skill_name or "Lâmina Oculta" in skill_name or "Véu" in skill_name or "Escudo" in skill_name or "Corpo de Aço" in skill_name or "Aljava" in skill_name or "Rajada de Precisão" in skill_name or "Lâmina Sombria" in skill_name or "Vento Cortante" in skill_name or "Chama Crítica" in skill_name or "Passo Fantasma" in skill_name


func _is_heal_skill(skill_name: String) -> bool:
	return "Cura" in skill_name or "Selo de Cura" in skill_name


func set_class(class_name_key: String) -> void:
	if not GameData.CLASS_NAMES.has(class_name_key):
		return
	current_class = class_name_key
	doctrine_index = 0
	weapon_style_index = 0
	shared_skill_slots = [0, 1, 2]
	var material := StandardMaterial3D.new()
	match current_class:
		"Guerreiro":
			material.albedo_color = Color(0.7, 0.78, 0.88)
		"Ninja":
			material.albedo_color = Color(0.27, 0.62, 0.58)
		"Bruxo":
			material.albedo_color = Color(0.47, 0.3, 0.58)
		"Mago":
			material.albedo_color = Color(0.68, 0.55, 0.84)
	$Body.material_override = material
	_update_body_visual()
	_update_weapon_visual()
	notice.emit("Classe alterada: %s." % current_class)
	state_changed.emit()


func set_weapon_style(index: int) -> void:
	weapon_style_index = clampi(index, 0, GameData.WEAPONS[current_class].size() - 1)
	_update_weapon_visual()
	state_changed.emit()


func get_weapon_name() -> String:
	return GameData.WEAPONS[current_class][weapon_style_index]


func set_doctrine(index: int) -> void:
	doctrine_index = clampi(index, 0, 1)
	state_changed.emit()


func cycle_shared_skill(slot: int, use_scroll := false) -> void:
	if slot < 0 or slot >= shared_skill_slots.size():
		return
	if use_scroll and int(inventory["shared_change_scroll"]) > 0:
		inventory["shared_change_scroll"] -= 1
		_remove_storage_item("shared_change_scroll", 1)
	elif int(inventory["gold"]) >= 100:
		inventory["gold"] -= 100
	else:
		notice.emit("Trocar uma habilidade custa 100 moedas.")
		return
	shared_skill_slots[slot] = (shared_skill_slots[slot] + 1) % GameData.SHARED_SKILLS[current_class].size()
	state_changed.emit()


func add_experience(amount: int) -> void:
	if level >= 40:
		return
	experience += amount
	var requirement := get_experience_requirement()
	while experience >= requirement and level < 40:
		experience -= requirement
		level += 1
		status_points += 4
		health = maximum_health
		mana = maximum_mana
		notice.emit("Nível %d! +4 pontos de atributo." % level)
		requirement = get_experience_requirement()
	state_changed.emit()


func get_experience_requirement() -> int:
	return level * 300


func reward_kill(enemy_level: int, rank: String, region_index: int, drop_position: Vector3) -> void:
	var region: Dictionary = GameData.REGIONS[region_index]
	var reward_multiplier := 1
	if rank == "Subchefe":
		reward_multiplier = 5
	elif rank == "Chefe":
		reward_multiplier = 18
	var coin_amount := 10 * enemy_level * reward_multiplier
	_spawn_world_drop("gold", "Moedas", coin_amount, drop_position)
	add_experience(20 * enemy_level * reward_multiplier)

	var material_name := ""
	var material_count := 0
	if rank == "Chefe":
		material_name = region["rare_material"]
		material_count = randi_range(1, 2)
	elif rank == "Subchefe" and randf() < 0.68:
		material_name = region["intermediate_material"]
		material_count = randi_range(1, 2)
	elif rank == "Comum" and randf() < 0.35:
		material_name = region["common_material"]
		material_count = 1
	if not material_name.is_empty():
		_spawn_world_drop("material", material_name, material_count, drop_position)

	if rank == "Chefe" and randf() < 0.18:
		_spawn_world_drop("protection_scroll", "Pergaminho de Proteção", 1, drop_position)
	elif rank == "Subchefe" and randf() < 0.08:
		_spawn_world_drop("shared_change_scroll", "Pergaminho de Troca", 1, drop_position)
	if rank == "Subchefe" and randf() < 0.03:
		_spawn_world_drop("protection_scroll", "Pergaminho de Proteção", 1, drop_position)
	if randf() < 0.15:
		match randi_range(0, 4):
			0:
				_spawn_world_drop("health", "Poção de Vida", 1, drop_position)
			1:
				_spawn_world_drop("mana", "Poção de Mana", 1, drop_position)
			2:
				_spawn_world_drop("stamina", "Poção de Fôlego", 1, drop_position)
			3:
				_spawn_world_drop("movement", "Poção de Velocidade", 1, drop_position)
			4:
				_spawn_world_drop("attack", "Elixir de Ataque", 1, drop_position)
	var equipment_chance := 0.04
	if rank == "Subchefe":
		equipment_chance = randf_range(0.15, 0.20)
	elif rank == "Chefe":
		equipment_chance = 0.5
	else:
		equipment_chance = randf_range(0.03, 0.05)
	if randf() < equipment_chance:
		if not inventory["has_weapon"]:
			var dropped_refine_level := 1 if rank == "Chefe" and randf() < 0.5 else 0
			_spawn_world_drop("weapon", ItemData.item_name(ItemData.DEFAULT_WEAPON, dropped_refine_level), 1, drop_position, dropped_refine_level)
		else:
			_spawn_world_drop("powder", "Pó de Forja", randi_range(1, 3), drop_position)
	state_changed.emit()
	notice.emit("+%d XP · saque no chão" % (20 * enemy_level * reward_multiplier))


func _spawn_world_drop(item_kind: String, item_name: String, amount: int, drop_position: Vector3, item_refine_level := 0) -> void:
	var main_node := get_tree().get_first_node_in_group("main")
	if not is_instance_valid(main_node) or not main_node.has_method("spawn_drop"):
		push_error("Não foi possível criar o drop: nó principal ausente.")
		return
	main_node.spawn_drop(item_kind, item_name, amount, drop_position, item_refine_level)


func attempt_refine(use_protection: bool) -> String:
	var refine_level: int = inventory["refine_level"]
	if not inventory["has_weapon"]:
		return "Você não possui arma para refinar."
	if refine_level >= 10:
		return "A arma já está em +10."

	var cost: int = GameData.REFINE_COSTS[refine_level]
	if int(inventory["gold"]) < cost:
		return "Moedas insuficientes."
	if int(inventory["powder"]) <= 0:
		return "Falta Pó de Forja."
	var region_index := MapData.get_region_index(global_position)
	var region: Dictionary = GameData.REGIONS[region_index]
	var materials: Dictionary = inventory["materials"]
	var needed := get_refine_materials(refine_level)
	for material_name in needed:
		if int(materials.get(material_name, 0)) < 1:
			return "Falta material: %s." % material_name
	if use_protection and int(inventory["protection_scroll"]) <= 0:
		return "Você não tem Pergaminho de Proteção."

	inventory["gold"] -= cost
	inventory["powder"] -= 1
	for material_name in needed:
		materials[material_name] -= 1
		_remove_storage_item("material", 1, material_name)
	_remove_storage_item("powder", 1)
	if use_protection:
		inventory["protection_scroll"] -= 1
		_remove_storage_item("protection_scroll", 1)

	if randi_range(1, 100) <= GameData.REFINE_CHANCES[refine_level]:
		inventory["refine_level"] += 1
		_update_weapon_visual()
		_update_weapon_storage()
		state_changed.emit()
		return "Sucesso! Arma aprimorada para +%d." % inventory["refine_level"]

	if not use_protection:
		inventory["has_weapon"] = false
		_update_weapon_visual()
		_remove_storage_item("weapon", 1)
		state_changed.emit()
		return "Falha! A arma foi destruída."
	state_changed.emit()
	return "Falha protegida. A arma foi preservada."


func recycle_weapon() -> String:
	if not inventory["has_weapon"]:
		return "Não há equipamento para reciclar."
	var refine_level: int = inventory["refine_level"]
	inventory["has_weapon"] = false
	_remove_storage_item("weapon", 1)
	if refine_level <= 2:
		var powder_amount_low := randi_range(1, 3)
		inventory["powder"] += powder_amount_low
		_store_item("powder", "Pó de Forja", powder_amount_low)
	elif refine_level <= 5:
		var powder_amount_medium := randi_range(4, 6)
		inventory["powder"] += powder_amount_medium
		_store_item("powder", "Pó de Forja", powder_amount_medium)
		var region: Dictionary = GameData.REGIONS[MapData.get_region_index(global_position)]
		var common: String = region["common_material"]
		inventory["materials"][common] = int(inventory["materials"].get(common, 0)) + 1
		_store_item("material", common, 1)
	else:
		var powder_amount_high := randi_range(6, 9)
		inventory["powder"] += powder_amount_high
		_store_item("powder", "Pó de Forja", powder_amount_high)
	inventory["gold"] += 10 + refine_level * 5
	_update_weapon_visual()
	state_changed.emit()
	return "Equipamento reciclado em Pó de Forja e moedas."


func restore_weapon() -> void:
	inventory["has_weapon"] = true
	inventory["refine_level"] = 0
	_update_weapon_storage()
	_update_weapon_visual()
	state_changed.emit()


func buy_weapon() -> String:
	if inventory["has_weapon"]:
		return "Você já possui um equipamento."
	if int(inventory["gold"]) < 250:
		return "A arma básica custa 250 moedas."
	inventory["gold"] -= 250
	inventory["has_weapon"] = true
	inventory["refine_level"] = 0
	_update_weapon_storage()
	_update_weapon_visual()
	state_changed.emit()
	return "Arma básica comprada."


func fuse_materials(region_index: int) -> String:
	var region: Dictionary = GameData.REGIONS[clampi(region_index, 0, GameData.REGIONS.size() - 1)]
	var common: String = region["common_material"]
	var materials: Dictionary = inventory["materials"]
	if int(materials.get(common, 0)) < 10 or int(inventory["gold"]) < 50:
		return "Fusão exige 10 materiais comuns e 50 moedas."
	materials[common] -= 10
	materials[region["intermediate_material"]] = int(materials.get(region["intermediate_material"], 0)) + 1
	_remove_storage_item("material", 10, common)
	_store_item("material", str(region["intermediate_material"]), 1)
	inventory["gold"] -= 50
	state_changed.emit()
	return "Fusão concluída: 1 %s." % region["intermediate_material"]


func _closest_enemy(max_distance: float) -> Node3D:
	var closest: Node3D
	var closest_distance := max_distance
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var distance := _flat_distance_to(enemy)
		if distance < closest_distance:
			closest = enemy
			closest_distance = distance
	return closest


func _flat_distance_to(target: Node3D) -> float:
	var offset := target.global_position - global_position
	offset.y = 0.0
	return offset.length()


func _face_target(target: Node3D) -> void:
	var direction := target.global_position - global_position
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		rotation.y = atan2(direction.x, direction.z)


func take_damage(amount: int, damage_type := "physical") -> void:
	if health <= 0:
		return
	if damage_type == "physical":
		amount = maxi(1, amount - get_defense() * 3)
		amount = maxi(1, int(round(float(amount) * (1.0 - get_physical_resistance() / 100.0))))
	elif damage_type == "magic":
		amount = maxi(1, int(round(float(amount) * (1.0 - get_magic_protection() / 100.0))))
	else:
		push_error("Tipo de dano desconhecido: %s" % damage_type)
		return
	if buff_defense_bonus > 0:
		amount = maxi(1, int(round(float(amount) * (1.0 - float(buff_defense_bonus) / 100.0))))
	health = maxi(health - amount, 0)
	health_changed.emit(health, maximum_health)
	if health == 0:
		visible = false
		set_physics_process(false)
		notice.emit("Você foi derrotado. Retornando ao ponto inicial...")
		_respawn_after_death()


func _respawn_after_death() -> void:
	await get_tree().create_timer(4.0).timeout
	if not is_inside_tree():
		return
	global_position = respawn_position
	velocity = Vector3.ZERO
	health = maximum_health
	mana = maximum_mana
	visible = true
	set_physics_process(true)
	health_changed.emit(health, maximum_health)
	state_changed.emit()
	notice.emit("Você voltou ao combate.")
