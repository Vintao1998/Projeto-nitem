extends SubViewportContainer

const CharacterAnimator = preload("res://scripts/character_animator.gd")

var player: CharacterBody3D


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.name = "PreviewViewport"
	viewport.own_world_3d = true
	viewport.size = Vector2i(220, 280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)

	var environment := WorldEnvironment.new()
	var scene_environment := Environment.new()
	scene_environment.background_mode = Environment.BG_COLOR
	scene_environment.background_color = Color("252a2d")
	scene_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	scene_environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	scene_environment.ambient_light_energy = 0.8
	environment.environment = scene_environment
	viewport.add_child(environment)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -35, 0)
	light.light_energy = 1.4
	viewport.add_child(light)

	var model := Node3D.new()
	model.name = "PreviewModel"
	viewport.add_child(model)
	model.add_child(player.get_node("Body").duplicate())
	model.add_child(player.get_node("Model").duplicate())
	var ninja_model := player.get_node("NinjaModel").duplicate() as Node3D
	model.add_child(ninja_model)
	CharacterAnimator.pose_idle(ninja_model, CharacterAnimator.NINJA)
	var bruxo_model := player.get_node("BruxoModel").duplicate() as Node3D
	model.add_child(bruxo_model)
	CharacterAnimator.pose_idle(bruxo_model, CharacterAnimator.BRUXO)
	var mago_model := player.get_node("MagoModel").duplicate() as Node3D
	model.add_child(mago_model)
	CharacterAnimator.pose_idle(mago_model, CharacterAnimator.MAGO)
	model.add_child(player.get_node("Sword").duplicate())

	var pedestal := MeshInstance3D.new()
	var pedestal_mesh := CylinderMesh.new()
	pedestal_mesh.top_radius = 1.05
	pedestal_mesh.bottom_radius = 1.1
	pedestal_mesh.height = 0.12
	var pedestal_material := StandardMaterial3D.new()
	pedestal_material.albedo_color = Color("554735")
	pedestal_mesh.material = pedestal_material
	pedestal.mesh = pedestal_mesh
	pedestal.position.y = -0.07
	viewport.add_child(pedestal)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.2
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(3, 2.2, -5), Vector3(0, 0.9, 0))
	camera.current = true
