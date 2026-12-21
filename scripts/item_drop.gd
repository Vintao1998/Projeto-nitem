extends RigidBody3D

const ItemData = preload("res://scripts/item_data.gd")

var item_kind := "gold"
var item_name := "Moedas"
var amount := 1
var item_refine_level := 0
var player: CharacterBody3D
var collected := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	input_ray_pickable = true
	mass = 0.35
	linear_damp = 1.5
	angular_damp = 2.0
	input_event.connect(_on_input_event)

	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.42
	collision.shape = sphere
	add_child(collision)

	var mesh_instance := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = _item_color()
	material.roughness = 0.34
	material.metallic = 0.65 if item_kind == "gold" or item_kind == "weapon" else 0.0
	material.emission_enabled = item_kind in ["movement", "attack"]
	material.emission = material.albedo_color * 0.35
	if item_kind == "gold":
		var coin_mesh := CylinderMesh.new()
		coin_mesh.top_radius = 0.32
		coin_mesh.bottom_radius = 0.32
		coin_mesh.height = 0.09
		mesh_instance.mesh = coin_mesh
	elif item_kind == "weapon":
		var weapon_model := ItemData.create_model(ItemData.DEFAULT_WEAPON)
		weapon_model.position.y = 0.3
		weapon_model.rotation_degrees = Vector3(0.0, 0.0, -70.0)
		add_child(weapon_model)
	else:
		var item_mesh := SphereMesh.new()
		item_mesh.radius = 0.3
		item_mesh.height = 0.6
		mesh_instance.mesh = item_mesh
	if item_kind != "weapon":
		mesh_instance.material_override = material
		mesh_instance.position.y = 0.22
		add_child(mesh_instance)

	var label := Label3D.new()
	label.name = "DropLabel"
	label.text = "%s\n×%d" % [item_name, amount]
	label.position.y = 0.82
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 18
	label.modulate = Color(1.0, 0.94, 0.78)
	add_child(label)

	var lifetime := get_tree().create_timer(180.0)
	lifetime.timeout.connect(queue_free)


func _item_color() -> Color:
	match item_kind:
		"gold":
			return Color(1.0, 0.75, 0.12)
		"health":
			return Color(0.9, 0.18, 0.14)
		"mana":
			return Color(0.2, 0.48, 1.0)
		"stamina":
			return Color(0.25, 0.8, 0.35)
		"movement":
			return Color(0.15, 0.9, 0.78)
		"attack", "powder":
			return Color(1.0, 0.42, 0.12)
		"protection_scroll", "shared_change_scroll":
			return Color(0.7, 0.4, 1.0)
		"weapon":
			return Color(0.72, 0.85, 1.0)
		_:
			return Color(0.65, 0.8, 0.35)


func _on_input_event(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	var selected := false
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		selected = mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed
	elif event is InputEventScreenTouch:
		selected = (event as InputEventScreenTouch).pressed
	if not selected:
		return
	get_viewport().set_input_as_handled()
	if collected:
		return
	if not is_instance_valid(player):
		push_error("Drop clicado sem jogador válido.")
		return
	collected = bool(player.call("collect_world_drop", item_kind, item_name, amount, item_refine_level, global_position))
	if collected:
		queue_free()
