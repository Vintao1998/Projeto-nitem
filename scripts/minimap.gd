extends Control

signal map_requested

const GameData = preload("res://scripts/game_data.gd")
const MAP_HALF_SIZE := 360.0
const REGION_DEPTH := 144.0
const MINIMAP_RADIUS := 20.0
const WORLD_SCALE := 3.0

var player: Node3D
var map_world: Node
var full_map := false
var render_surface := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not full_map and not render_surface:
		_create_round_surface()


func _create_round_surface() -> void:
	var container := SubViewportContainer.new()
	container.name = "RoundMapTexture"
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mask_shader := Shader.new()
	mask_shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 centered_uv = UV - vec2(0.5);
	float distance_from_center = length(centered_uv);
	if (distance_from_center >= 0.5) {
		discard;
	}
	COLOR.a *= 1.0 - smoothstep(0.48, 0.5, distance_from_center);
}
"""
	var mask_material := ShaderMaterial.new()
	mask_material.shader = mask_shader
	container.material = mask_material
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var map_surface := Control.new()
	map_surface.set_script(load("res://scripts/minimap.gd"))
	map_surface.set("player", player)
	map_surface.set("map_world", map_world)
	map_surface.set("render_surface", true)
	map_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(map_surface)
	container.add_child(viewport)
	add_child(container)


func _gui_input(event: InputEvent) -> void:
	if full_map:
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed:
			map_requested.emit()
			accept_event()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			map_requested.emit()
			accept_event()


func _process(_delta: float) -> void:
	if full_map or render_surface:
		queue_redraw()


func _draw() -> void:
	if not full_map and not render_surface:
		return
	if not is_instance_valid(player):
		return
	var map_rect := Rect2(Vector2.ZERO, size)
	draw_rect(map_rect, Color(0.04, 0.08, 0.08, 0.92), true)
	var west_edge := -MAP_HALF_SIZE if full_map else player.global_position.x - MINIMAP_RADIUS
	var east_edge := MAP_HALF_SIZE if full_map else player.global_position.x + MINIMAP_RADIUS
	for index in range(GameData.REGIONS.size()):
		var region: Dictionary = GameData.REGIONS[index]
		var north_edge := MAP_HALF_SIZE - REGION_DEPTH * float(index)
		var south_edge := north_edge - REGION_DEPTH
		var top_left := _map_position(Vector3(west_edge, 0, north_edge))
		var bottom_right := _map_position(Vector3(east_edge, 0, south_edge))
		draw_rect(Rect2(top_left, bottom_right - top_left), region["color"].darkened(0.18), true)
		if index > 0:
			var boundary_y := _map_position(Vector3(0, 0, north_edge)).y
			draw_line(Vector2(0, boundary_y), Vector2(size.x, boundary_y), Color(0.86, 0.9, 0.82, 0.7), 1.0)

	draw_line(_map_position(Vector3(0, 0, MAP_HALF_SIZE)), _map_position(Vector3(0, 0, -MAP_HALF_SIZE)), Color(0.68, 0.57, 0.38, 0.95), 3.0)
	draw_line(_map_position(Vector3(-90.0 * WORLD_SCALE, 0, 0)), _map_position(Vector3(90.0 * WORLD_SCALE, 0, 0)), Color(0.68, 0.57, 0.38, 0.95), 3.0)
	_draw_world_rect(Vector3(29, 0, -4) * WORLD_SCALE, Vector2(18, 47) * WORLD_SCALE, deg_to_rad(-12.0), Color(0.08, 0.68, 0.79, 0.95))
	_draw_world_rect(Vector3(38, 0, 25) * WORLD_SCALE, Vector2(32, 16) * WORLD_SCALE, deg_to_rad(20.0), Color(0.08, 0.68, 0.79, 0.95))
	_draw_world_rect(Vector3(20, 0, -34) * WORLD_SCALE, Vector2(27, 15) * WORLD_SCALE, deg_to_rad(-22.0), Color(0.08, 0.68, 0.79, 0.95))
	for region_index in range(GameData.REGIONS.size()):
		var dungeon_z := MAP_HALF_SIZE - REGION_DEPTH * (float(region_index) + 0.5) - 16.0 * WORLD_SCALE
		var dungeon_x := -96.0 * WORLD_SCALE if region_index % 2 == 0 else 96.0 * WORLD_SCALE
		var dungeon_position := Vector3(dungeon_x, 0, dungeon_z)
		if _is_visible(dungeon_position):
			draw_circle(_map_position(dungeon_position), 3.2, Color(0.95, 0.3, 0.24))
	for smith in get_tree().get_nodes_in_group("blacksmith"):
		if is_instance_valid(smith) and _is_visible(smith.global_position):
			draw_circle(_map_position(smith.global_position), 3.2, Color(1.0, 0.82, 0.28))

	if not full_map and map_world:
		for enemy in map_world.get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not _is_visible(enemy.global_position):
				continue
			var enemy_color := Color(0.95, 0.34, 0.23)
			if enemy.get("rank") == "Subchefe":
				enemy_color = Color(1.0, 0.66, 0.17)
			elif enemy.get("rank") == "Chefe":
				enemy_color = Color(0.95, 0.12, 0.22)
			draw_circle(_map_position(enemy.global_position), 2.4, enemy_color)

	var player_pos := _map_position(player.global_position)
	draw_circle(player_pos, 4.2, Color(0.94, 0.97, 0.88))
	if not full_map:
		var forward := -player.global_basis.z
		draw_line(player_pos, player_pos + Vector2(forward.x, forward.z) * 9.0, Color(0.94, 0.97, 0.88), 2.0)
	if full_map:
		draw_rect(map_rect, Color(0.86, 0.9, 0.82, 0.95), false, 2.0)
	else:
		var radius := minf(size.x, size.y) * 0.48
		draw_arc(size * 0.5, radius, 0.0, TAU, 64, Color(0.86, 0.9, 0.82, 0.95), 2.0, true)


func _draw_world_rect(center: Vector3, dimensions: Vector2, angle: float, color: Color) -> void:
	var points := PackedVector2Array()
	for corner in [
		Vector2(-dimensions.x * 0.5, -dimensions.y * 0.5),
		Vector2(dimensions.x * 0.5, -dimensions.y * 0.5),
		Vector2(dimensions.x * 0.5, dimensions.y * 0.5),
		Vector2(-dimensions.x * 0.5, dimensions.y * 0.5),
	]:
		var rotated: Vector2 = corner.rotated(angle)
		points.append(_map_position(center + Vector3(rotated.x, 0, rotated.y)))
	draw_colored_polygon(points, color)


func _is_visible(world_position: Vector3) -> bool:
	if full_map:
		return absf(world_position.x) <= MAP_HALF_SIZE and absf(world_position.z) <= MAP_HALF_SIZE
	return absf(world_position.x - player.global_position.x) <= MINIMAP_RADIUS and absf(world_position.z - player.global_position.z) <= MINIMAP_RADIUS


func _map_position(world_position: Vector3) -> Vector2:
	if full_map:
		var normalized_x := (world_position.x + MAP_HALF_SIZE) / (MAP_HALF_SIZE * 2.0)
		var normalized_z := (MAP_HALF_SIZE - world_position.z) / (MAP_HALF_SIZE * 2.0)
		return Vector2(normalized_x * size.x, normalized_z * size.y)
	var normalized_x := (world_position.x - player.global_position.x + MINIMAP_RADIUS) / (MINIMAP_RADIUS * 2.0)
	var normalized_z := (player.global_position.z + MINIMAP_RADIUS - world_position.z) / (MINIMAP_RADIUS * 2.0)
	return Vector2(normalized_x * size.x, normalized_z * size.y)
