extends Control

signal map_requested

const GameData = preload("res://scripts/game_data.gd")
const MapData = preload("res://scripts/map_data.gd")
const MAP_HALF_SIZE := MapData.MAP_HALF_SIZE
const MINIMAP_RADIUS := 50.0
const MAP_TEXTURE: Texture2D = preload("res://assets/mapa/minimapa.png")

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
	draw_rect(map_rect, Color(0.13, 0.36, 0.62), true)
	_draw_terrain(map_rect)
	for i in range(MapData.AREA_PX.size()):
		var area_pos := MapData.area_center(i)
		if _is_visible(area_pos):
			draw_circle(_map_position(area_pos), 3.2, Color(0.95, 0.3, 0.24))
	for npc_px in MapData.NPC_PX:
		var npc_pos := MapData.px_to_world(npc_px)
		if _is_visible(npc_pos):
			draw_circle(_map_position(npc_pos), 2.6, Color(0.9, 0.8, 0.45))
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


func _draw_terrain(map_rect: Rect2) -> void:
	var texture_size := MAP_TEXTURE.get_size()
	if full_map:
		draw_texture_rect(MAP_TEXTURE, map_rect, false)
		return
	var texels_per_meter := texture_size.x / (MAP_HALF_SIZE * 2.0)
	var center := (Vector2(player.global_position.x, player.global_position.z) + Vector2(MAP_HALF_SIZE, MAP_HALF_SIZE)) * texels_per_meter
	var half_extent := MINIMAP_RADIUS * texels_per_meter
	draw_texture_rect_region(MAP_TEXTURE, map_rect, Rect2(center - Vector2(half_extent, half_extent), Vector2(half_extent, half_extent) * 2.0))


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
		var normalized_z := (world_position.z + MAP_HALF_SIZE) / (MAP_HALF_SIZE * 2.0)
		return Vector2(normalized_x * size.x, normalized_z * size.y)
	var normalized_x := (world_position.x - player.global_position.x + MINIMAP_RADIUS) / (MINIMAP_RADIUS * 2.0)
	var normalized_z := (world_position.z - player.global_position.z + MINIMAP_RADIUS) / (MINIMAP_RADIUS * 2.0)
	return Vector2(normalized_x * size.x, normalized_z * size.y)
