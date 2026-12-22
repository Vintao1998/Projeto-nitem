extends CanvasLayer

const GameData = preload("res://scripts/game_data.gd")
const MapData = preload("res://scripts/map_data.gd")
const ItemData = preload("res://scripts/item_data.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const JoystickScript = preload("res://scripts/virtual_joystick.gd")
const DragDropButtonScript = preload("res://scripts/drag_drop_button.gd")
const EquipmentDisplayScript = preload("res://scripts/equipment_display.gd")
const CharacterPreviewScript = preload("res://scripts/character_preview.gd")
const XPOrbsScript = preload("res://scripts/xp_orbs.gd")

var game: Node3D
var player: CharacterBody3D
var skill_buttons: Array[Button] = []
var health_bar: ProgressBar
var mana_bar: ProgressBar
var status_text: Label
var region_text: Label
var coordinates_label: Label
var toast_label: Label
var toast_timer := 0.0
var modal: PanelContainer
var modal_title: Label
var modal_content: VBoxContainer
var modal_scroll: ScrollContainer
var play_time_label: Label
var inventory_health_label: Label
var inventory_mana_label: Label
var menu_list: VBoxContainer
var active_panel := ""
var inventory_toggle_button: Button
var inventory_open_button: Button
var inventory_quick_row: HBoxContainer
var inventory_quick_buttons: Array[Button] = []
var protect_toggle: CheckButton
var panel_refresh_queued := false
var blacksmith_button: Button
var consumable_buttons: Array[Button] = []
var camera_touch_index := -1
var camera_touches: Dictionary = {}
var pinch_distance := 0.0
var mouse_camera_drag := false


func setup(game_node: Node3D, player_node: CharacterBody3D) -> void:
	game = game_node
	player = player_node
	_build_ui()
	player.health_changed.connect(_on_health_changed)
	player.state_changed.connect(_on_state_changed)
	player.notice.connect(_show_notice)
	_refresh()


func _process(delta: float) -> void:
	toast_timer = maxf(toast_timer - delta, 0.0)
	toast_label.visible = toast_timer > 0.0
	_refresh_status()
	coordinates_label.text = "X: %d  ·  Z: %d" % [roundi(player.global_position.x), roundi(player.global_position.z)]
	if is_instance_valid(play_time_label):
		play_time_label.text = "Tempo de jogo: %s" % player.get_play_time_text()
	if is_instance_valid(inventory_health_label):
		inventory_health_label.text = "HP  %d / %d" % [player.health, player.maximum_health]
	if is_instance_valid(inventory_mana_label):
		inventory_mana_label.text = "MP  %d / %d" % [player.mana, player.maximum_mana]


func _unhandled_input(event: InputEvent) -> void:
	if modal and modal.visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			camera_touches[touch.index] = touch.position
			if camera_touches.size() == 1:
				camera_touch_index = touch.index
			elif camera_touches.size() == 2:
				camera_touch_index = -1
				pinch_distance = _get_pinch_distance()
		elif not touch.pressed and touch.index == camera_touch_index:
			camera_touch_index = -1
			camera_touches.erase(touch.index)
		elif not touch.pressed:
			camera_touches.erase(touch.index)
			camera_touch_index = -1
			pinch_distance = _get_pinch_distance() if camera_touches.size() == 2 else 0.0
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if camera_touches.has(drag.index):
			camera_touches[drag.index] = drag.position
		if camera_touches.size() >= 2:
			var new_pinch_distance := _get_pinch_distance()
			if pinch_distance > 0.0:
				player.zoom_camera((pinch_distance - new_pinch_distance) * 0.035)
			pinch_distance = new_pinch_distance
			get_viewport().set_input_as_handled()
		elif drag.index == camera_touch_index:
			player.rotate_camera(drag.relative)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			mouse_camera_drag = mouse_button.pressed
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			player.zoom_camera(-1.0)
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			player.zoom_camera(1.0)
	elif event is InputEventMouseMotion and mouse_camera_drag:
		player.rotate_camera((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()


func _get_pinch_distance() -> float:
	var positions: Array = camera_touches.values()
	if positions.size() < 2:
		return 0.0
	return positions[0].distance_to(positions[1])


func _build_ui() -> void:
	var root := Control.new()
	root.name = "Overlay"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root)

	var top_left := PanelContainer.new()
	top_left.position = Vector2(18, 18)
	top_left.custom_minimum_size = Vector2(300, 128)
	_style_panel(top_left, Color(0.025, 0.04, 0.05, 0.83))
	root.add_child(top_left)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 3)
	top_left.add_child(stats)
	status_text = _label("Guerreiro Nv. 1  |  500 moedas", 17)
	stats.add_child(status_text)
	health_bar = _make_bar(Color(0.8, 0.16, 0.14), 280, 18)
	mana_bar = _make_bar(Color(0.18, 0.43, 0.88), 280, 14)
	stats.add_child(health_bar)
	stats.add_child(mana_bar)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	stats.add_child(xp_row)
	var xp_label := _label("EXP", 12)
	xp_label.custom_minimum_size = Vector2(32, 34)
	xp_row.add_child(xp_label)
	var xp_orbs = XPOrbsScript.new()
	xp_orbs.name = "ExperienceOrbs"
	xp_orbs.player = player
	xp_orbs.custom_minimum_size = Vector2(150, 34)
	xp_row.add_child(xp_orbs)
	region_text = _label("Campos da Aurora · Nv. 1–5", 13)
	stats.add_child(region_text)

	var minimap = MinimapScript.new()
	minimap.name = "Minimap"
	minimap.player = player
	minimap.map_world = game
	minimap.map_requested.connect(_open_map)
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -140
	minimap.offset_top = 18
	minimap.offset_right = -20
	minimap.offset_bottom = 138
	root.add_child(minimap)
	coordinates_label = _label("X: 0  ·  Z: 0", 12)
	coordinates_label.name = "CoordinatesLabel"
	coordinates_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coordinates_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	coordinates_label.offset_left = -160
	coordinates_label.offset_top = 140
	coordinates_label.offset_right = -20
	coordinates_label.offset_bottom = 162
	root.add_child(coordinates_label)

	var menu_button := _make_button("☰  MENU", Vector2(126, 44), 13)
	menu_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu_button.offset_left = -146
	menu_button.offset_top = 164
	menu_button.offset_right = -20
	menu_button.offset_bottom = 208
	menu_button.pressed.connect(_open_main_menu)
	root.add_child(menu_button)
	inventory_open_button = _make_button("🧰", Vector2(56, 48), 24)
	inventory_open_button.name = "OpenInventoryButton"
	inventory_open_button.tooltip_text = "Abrir inventário"
	inventory_open_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	inventory_open_button.offset_left = -76
	inventory_open_button.offset_top = 216
	inventory_open_button.offset_right = -20
	inventory_open_button.offset_bottom = 264
	inventory_open_button.pressed.connect(_open_inventory)
	root.add_child(inventory_open_button)

	var joystick := JoystickScript.new()
	joystick.name = "VirtualJoystick"
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.offset_left = 22
	joystick.offset_top = -190
	joystick.offset_right = 190
	joystick.offset_bottom = -22
	root.add_child(joystick)
	joystick.input_changed.connect(player.set_mobile_input)

	var skill_anchor := Vector2(0.78, 0.73)
	for slot in range(6):
		var angle := -PI * 0.5 + float(slot) * TAU / 6.0
		var skill_offset := Vector2(cos(angle), sin(angle)) * 102.0
		var skill_button := _make_button("", Vector2(68, 68), 15)
		skill_button.pressed.connect(_on_skill_pressed.bind(slot))
		skill_button.tooltip_text = ""
		_anchor_control(skill_button, skill_anchor, skill_offset, Vector2(68, 68))
		root.add_child(skill_button)
		skill_buttons.append(skill_button)

	var attack_button := _make_button("ATACAR", Vector2(86, 86), 14)
	_anchor_control(attack_button, skill_anchor, Vector2.ZERO, Vector2(86, 86))
	attack_button.pressed.connect(player.perform_attack)
	root.add_child(attack_button)

	blacksmith_button = _make_button("FALAR\nFERREIRO", Vector2(112, 58), 12)
	_anchor_control(blacksmith_button, Vector2(0.78, 0.43), Vector2.ZERO, Vector2(112, 58))
	blacksmith_button.visible = false
	blacksmith_button.pressed.connect(_open_panel.bind("forge"))
	root.add_child(blacksmith_button)

	var consumable_bar := HBoxContainer.new()
	consumable_bar.name = "ConsumableBar"
	consumable_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	consumable_bar.offset_left = -160
	consumable_bar.offset_top = -72
	consumable_bar.offset_right = 160
	consumable_bar.offset_bottom = -16
	consumable_bar.add_theme_constant_override("separation", 6)
	root.add_child(consumable_bar)
	for slot in range(5):
		var item_button = DragDropButtonScript.new()
		item_button.custom_minimum_size = Vector2(56, 52)
		item_button.add_theme_font_size_override("font_size", 12)
		item_button.focus_mode = Control.FOCUS_NONE
		item_button.quick_slot_index = slot
		item_button.hud = self
		item_button.pressed.connect(_on_consumable_pressed.bind(slot))
		consumable_bar.add_child(item_button)
		consumable_buttons.append(item_button)

	var menu_panel := PanelContainer.new()
	menu_panel.name = "GameMenuPanel"
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	menu_panel.offset_left = -360
	menu_panel.offset_top = -235
	menu_panel.offset_right = 360
	menu_panel.offset_bottom = 235
	menu_panel.visible = false
	_style_panel(menu_panel, Color(0.035, 0.055, 0.065, 0.97))
	root.add_child(menu_panel)
	modal = menu_panel
	var modal_box := VBoxContainer.new()
	modal_box.add_theme_constant_override("separation", 8)
	modal.add_child(modal_box)
	var header := HBoxContainer.new()
	modal_box.add_child(header)
	modal_title = _label("Menu", 20)
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(modal_title)
	inventory_toggle_button = _make_button("BÔNUS", Vector2(110, 42), 12)
	inventory_toggle_button.visible = false
	inventory_toggle_button.pressed.connect(_open_panel.bind("bonuses"))
	header.add_child(inventory_toggle_button)
	var close_button := _make_button("FECHAR", Vector2(96, 42), 12)
	close_button.pressed.connect(_close_modal)
	header.add_child(close_button)
	var modal_body := HBoxContainer.new()
	modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 12)
	modal_box.add_child(modal_body)
	menu_list = VBoxContainer.new()
	menu_list.custom_minimum_size = Vector2(142, 0)
	menu_list.add_theme_constant_override("separation", 6)
	modal_body.add_child(menu_list)
	for entry in [["PERSONAGEM", "character"], ["BÔNUS", "bonuses"], ["HABILIDADES", "skills"], ["MISSÕES", "quests"], ["MAPA", "map"]]:
		var menu_entry := _make_button(entry[0], Vector2(138, 46), 12)
		menu_entry.pressed.connect(_select_menu_entry.bind(entry[1]))
		menu_list.add_child(menu_entry)
	modal_scroll = ScrollContainer.new()
	modal_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_body.add_child(modal_scroll)
	modal_content = VBoxContainer.new()
	modal_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_content.add_theme_constant_override("separation", 8)
	modal_scroll.add_child(modal_content)
	inventory_quick_row = HBoxContainer.new()
	inventory_quick_row.name = "InventoryQuickSlots"
	inventory_quick_row.alignment = BoxContainer.ALIGNMENT_CENTER
	inventory_quick_row.add_theme_constant_override("separation", 6)
	inventory_quick_row.visible = false
	modal_box.add_child(inventory_quick_row)
	inventory_quick_row.add_child(_label("ARRASTE PARA:", 12))
	for slot in range(5):
		var quick_button = DragDropButtonScript.new()
		quick_button.name = "QuickSlot%d" % (slot + 1)
		quick_button.custom_minimum_size = Vector2(64, 42)
		quick_button.quick_slot_index = slot
		quick_button.hud = self
		quick_button.focus_mode = Control.FOCUS_NONE
		quick_button.add_theme_font_size_override("font_size", 12)
		_style_slot(quick_button)
		quick_button.pressed.connect(_on_consumable_pressed.bind(slot))
		inventory_quick_row.add_child(quick_button)
		inventory_quick_buttons.append(quick_button)

	toast_label = _label("", 16)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_label.offset_left = -270
	toast_label.offset_top = -158
	toast_label.offset_right = 270
	toast_label.offset_bottom = -110
	toast_label.visible = false
	root.add_child(toast_label)


func _make_bar(fill_color: Color, width: float, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, height)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _make_button(text: String, button_size: Vector2, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = button_size
	button.add_theme_font_size_override("font_size", font_size)
	button.focus_mode = Control.FOCUS_NONE
	return button


func _anchor_control(control: Control, anchor: Vector2, offset: Vector2, control_size: Vector2) -> void:
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = offset.x - control_size.x * 0.5
	control.offset_right = offset.x + control_size.x * 0.5
	control.offset_top = offset.y - control_size.y * 0.5
	control.offset_bottom = offset.y + control_size.y * 0.5


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.93, 0.94, 0.88))
	return label


func _style_panel(panel: PanelContainer, color: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(0.58, 0.48, 0.27, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)


func _refresh() -> void:
	if not is_instance_valid(player):
		return
	health_bar.max_value = player.maximum_health
	health_bar.value = player.health
	mana_bar.max_value = player.maximum_mana
	mana_bar.value = player.mana
	_refresh_status()
	_refresh_skill_buttons()
	_queue_panel_refresh()


func _on_health_changed(_current: int, _maximum: int) -> void:
	health_bar.max_value = player.maximum_health
	health_bar.value = player.health


func _refresh_status() -> void:
	if not is_instance_valid(player):
		return
	health_bar.max_value = player.maximum_health
	health_bar.value = player.health
	mana_bar.max_value = player.maximum_mana
	mana_bar.value = player.mana
	status_text.text = "%s Nv.%d  |  %d moedas" % [player.current_class, player.level, player.inventory["gold"]]
	var region_index := MapData.get_region_index(player.global_position)
	var region: Dictionary = GameData.REGIONS[region_index]
	region_text.text = "%s · Nv. %d–%d" % [region["name"], region["levels"].x, region["levels"].y]
	var names: Array = player.get_skill_names()
	for slot in range(skill_buttons.size()):
		var cooldown: float = player.skill_cooldowns[slot]
		skill_buttons[slot].text = "CD" if cooldown > 0.0 else _skill_glyph(names[slot])
		skill_buttons[slot].tooltip_text = "%s · %.1fs" % [names[slot], cooldown] if cooldown > 0.0 else names[slot]
	_refresh_consumable_buttons()


func _refresh_skill_buttons() -> void:
	if skill_buttons.is_empty():
		return
	var names: Array = player.get_skill_names()
	for slot in range(skill_buttons.size()):
		var cooldown: float = player.skill_cooldowns[slot]
		skill_buttons[slot].text = "CD" if cooldown > 0.0 else _skill_glyph(names[slot])
		skill_buttons[slot].tooltip_text = "%s · %.1fs" % [names[slot], cooldown] if cooldown > 0.0 else names[slot]


func _skill_glyph(skill_name: String) -> String:
	var words := skill_name.replace("/", " ").split(" ", false)
	var initials := ""
	for word in words:
		if word.length() > 2 and word.to_lower() not in ["das", "dos", "de", "da", "do", "e"]:
			initials += word.left(1).to_upper()
			if initials.length() == 2:
				break
	if initials.is_empty():
		initials = skill_name.left(1).to_upper()
	return initials


func _refresh_consumable_buttons() -> void:
	var labels := {
		"health": ["HP", "Poção de Vida", "potions"],
		"mana": ["MP", "Poção de Mana", "mana_potions"],
		"stamina": ["FO", "Poção de Fôlego", "stamina_potions"],
		"movement": ["VM", "Poção de Velocidade", "movement_potions"],
		"attack": ["VA", "Elixir de Ataque", "attack_potions"],
		"empty": ["—", "Vazio", ""],
	}
	for slot in range(consumable_buttons.size()):
		var item_type: String = player.quick_slot_items[slot]
		var item_data: Array = labels[item_type]
		var count := int(player.inventory[item_data[2]]) if not item_data[2].is_empty() else 0
		consumable_buttons[slot].text = "%s\n%d" % [item_data[0], count] if count > 0 else item_data[0]
		consumable_buttons[slot].tooltip_text = "%s × %d" % [item_data[1], count] if count > 0 else item_data[1]
		consumable_buttons[slot].set("item_type", item_type)
		consumable_buttons[slot].disabled = false
		if slot < inventory_quick_buttons.size():
			inventory_quick_buttons[slot].text = consumable_buttons[slot].text
			inventory_quick_buttons[slot].tooltip_text = consumable_buttons[slot].tooltip_text
			inventory_quick_buttons[slot].set("item_type", item_type)


func _on_skill_pressed(slot: int) -> void:
	player.use_skill(slot)


func _on_consumable_pressed(slot: int) -> void:
	_show_notice(player.use_quick_slot(slot))


func set_blacksmith_available(available: bool) -> void:
	if is_instance_valid(blacksmith_button):
		blacksmith_button.visible = available


func _on_state_changed() -> void:
	_refresh()


func _show_notice(text: String) -> void:
	toast_label.text = text
	toast_label.visible = true
	toast_timer = 2.8


func _open_main_menu() -> void:
	modal.visible = true
	menu_list.visible = true
	inventory_toggle_button.visible = false
	inventory_quick_row.visible = false
	active_panel = "bonuses"
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	modal_title.text = "BÔNUS"
	_set_modal_size(false)
	_render_panel()


func _open_inventory() -> void:
	modal.visible = true
	menu_list.visible = false
	inventory_quick_row.visible = true
	active_panel = "inventory"
	modal_title.text = "PERSONAGEM · INVENTÁRIO"
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inventory_toggle_button.visible = true
	_set_inventory_modal_size()
	_style_panel(modal, Color(0.10, 0.08, 0.065, 0.98))
	_render_panel()


func _close_modal() -> void:
	modal.visible = false


func _set_inventory_modal_size() -> void:
	modal.offset_left = -500
	modal.offset_top = -315
	modal.offset_right = 500
	modal.offset_bottom = 315


func _open_map() -> void:
	modal.visible = true
	menu_list.visible = true
	inventory_toggle_button.visible = false
	inventory_quick_row.visible = false
	active_panel = "map"
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	modal_title.text = "MAPA COMPLETO"
	_set_modal_size(true)
	_render_panel()


func _set_modal_size(is_map: bool) -> void:
	_style_panel(modal, Color(0.035, 0.055, 0.065, 0.97))
	var half_width := 340.0 if is_map else 360.0
	var half_height := 225.0 if is_map else 235.0
	modal.offset_left = -half_width
	modal.offset_top = -half_height
	modal.offset_right = half_width
	modal.offset_bottom = half_height


func _select_menu_entry(panel_name: String) -> void:
	if panel_name in ["inventory", "character"]:
		_open_inventory()
		return
	active_panel = panel_name
	menu_list.visible = true
	inventory_toggle_button.visible = false
	inventory_quick_row.visible = false
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_set_modal_size(panel_name == "map")
	match panel_name:
		"character":
			modal_title.text = "PERSONAGEM"
		"bonuses":
			modal_title.text = "BÔNUS"
		"skills":
			modal_title.text = "HABILIDADES"
		"quests":
			modal_title.text = "MISSÕES"
		"map":
			modal_title.text = "MAPA COMPLETO"
	_render_panel()


func _open_panel(panel_name: String) -> void:
	if panel_name in ["inventory", "character"]:
		_open_inventory()
		return
	active_panel = panel_name
	modal.visible = true
	menu_list.visible = true
	inventory_toggle_button.visible = false
	inventory_quick_row.visible = false
	modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_set_modal_size(panel_name == "map")
	match panel_name:
		"character":
			modal_title.text = "PERSONAGEM"
		"skills":
			modal_title.text = "HABILIDADES"
		"bonuses":
			modal_title.text = "BÔNUS"
		"forge":
			modal_title.text = "FERREIRO · REFINO"
	_render_panel()


func _render_panel(preserve_scroll := false) -> void:
	var previous_scroll := modal_scroll.scroll_vertical
	play_time_label = null
	inventory_health_label = null
	inventory_mana_label = null
	for child in modal_content.get_children():
		child.free()
	modal_scroll.scroll_vertical = 0
	modal_scroll.scroll_horizontal = 0
	match active_panel:
		"bonuses":
			_render_bonuses()
		"skills":
			_render_skills()
		"inventory":
			_render_inventory()
		"forge":
			_render_forge()
		"quests":
			_render_quests()
		"map":
			_render_map()
	if preserve_scroll:
		_restore_scroll.call_deferred(previous_scroll, active_panel)


func _restore_scroll(position: int, panel_name: String) -> void:
	await get_tree().process_frame
	if modal.visible and active_panel == panel_name:
		modal_scroll.scroll_vertical = position


func _render_attributes(container: VBoxContainer) -> void:
	container.add_child(_label("ATRIBUTOS · base + bônus = total", 14))
	container.add_child(_label("Pontos livres: %d" % player.status_points, 13))
	for attribute in ["Força", "Vitalidade", "Defesa", "Inteligência"]:
		var row := HBoxContainer.new()
		var base: int = player.attributes[attribute]
		var bonus: int = player.attribute_bonuses[attribute]
		var total: int = player.get_attribute_total(attribute)
		var details := ""
		match attribute:
			"Força":
				var attack: Vector2i = player.get_attack_range()
				details = "Ataque %d–%d" % [attack.x, attack.y]
			"Vitalidade":
				details = "HP %d · Regen %.1f%%" % [player.maximum_health, player.get_health_regen_percent()]
			"Defesa":
				details = "Defesa %d · Evasão %.1f" % [player.get_defense(), player.get_evasion()]
			"Inteligência":
				details = "MP %d · Magia +%d%%" % [player.maximum_mana, total]
		var value_label := _label("%s: %d + %d = %d  ·  %s" % [attribute, base, bonus, total, details], 13)
		value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(value_label)
		var add_button := _make_button("+", Vector2(44, 38), 16)
		add_button.disabled = player.status_points <= 0
		add_button.pressed.connect(_on_allocate_stat.bind(attribute))
		row.add_child(add_button)
		container.add_child(row)


func _render_bonuses() -> void:
	var attack: Vector2i = player.get_attack_range()
	var weapon_magic: Vector2i = player.get_weapon_magic_attack()
	for text in [
		"Ataque físico: %d–%d" % [attack.x, attack.y],
		"Ataque mágico da arma: %d–%d" % [weapon_magic.x, weapon_magic.y],
		"HP máximo: %d · Regeneração: %.1f%% a cada 3 s" % [player.maximum_health, player.get_health_regen_percent()],
		"MP máximo: %d" % player.maximum_mana,
		"Defesa: %d · Redução fixa: %d de dano físico" % [player.get_defense(), player.get_defense() * 3],
		"Evasão: %.1f · Resistência física: %.1f%%" % [player.get_evasion(), player.get_physical_resistance()],
		"Proteção mágica: %.1f%%" % player.get_magic_protection(),
		"Ataque mágico: +%d%%" % player.get_attribute_total("Inteligência"),
		"Velocidade de movimento: %.1f%% / 250%%" % player.get_total_movement_speed_bonus(),
		"Velocidade de ataque: %.1f%% / 250%%" % player.get_total_attack_speed_bonus(),
		"Bônus de ataque ativo: +%d" % player.buff_attack_bonus,
		"Redução adicional ativa: %d%%" % player.buff_defense_bonus,
		"Proteção mágica aguarda inimigos com dano mágico.",
	]:
		var line := _label(text, 14)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		modal_content.add_child(line)


func _render_skills() -> void:
	modal_content.add_child(_label("Classe, arma e doutrina (provisório)", 15))
	var class_picker := OptionButton.new()
	for class_name_key in GameData.CLASS_NAMES:
		class_picker.add_item(class_name_key)
	class_picker.select(GameData.CLASS_NAMES.find(player.current_class))
	class_picker.item_selected.connect(_on_class_selected)
	modal_content.add_child(class_picker)

	var weapon_picker := OptionButton.new()
	for weapon_name in GameData.WEAPONS[player.current_class]:
		weapon_picker.add_item(weapon_name)
	weapon_picker.select(player.weapon_style_index)
	weapon_picker.item_selected.connect(_on_weapon_selected)
	modal_content.add_child(weapon_picker)

	var doctrine_button := _make_button("Doutrina: %s (toque para alternar)" % GameData.DOCTRINES[player.current_class][player.doctrine_index], Vector2(0, 44), 13)
	doctrine_button.pressed.connect(_toggle_doctrine)
	modal_content.add_child(doctrine_button)
	var description := _label("Três habilidades da doutrina e três compartilhadas. Escolha abaixo para trocar as compartilhadas.", 13)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modal_content.add_child(description)
	var names: Array = player.get_skill_names()
	for slot in range(6):
		var row := VBoxContainer.new()
		var skill_label := _label("%d. %s" % [slot + 1, names[slot]], 14)
		skill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(skill_label)
		if slot >= 3:
			var actions := HBoxContainer.new()
			row.add_child(actions)
			var coin_button := _make_button("100 moedas", Vector2(100, 38), 11)
			coin_button.pressed.connect(_on_cycle_shared.bind(slot - 3, false))
			actions.add_child(coin_button)
			var scroll_button := _make_button("Pergaminho ×%d" % player.inventory["shared_change_scroll"], Vector2(130, 38), 11)
			scroll_button.pressed.connect(_on_cycle_shared.bind(slot - 3, true))
			scroll_button.disabled = int(player.inventory["shared_change_scroll"]) <= 0
			actions.add_child(scroll_button)
		modal_content.add_child(row)


func _render_inventory() -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 20)
	modal_content.add_child(heading)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(identity)
	identity.add_child(_label("%s · Nível %d" % [player.character_name, player.level], 18))
	identity.add_child(_label("Classe: %s   ·   Honra: —   ·   Clã: —" % player.current_class, 13))
	play_time_label = _label("Tempo de jogo: %s" % player.get_play_time_text(), 13)
	identity.add_child(play_time_label)
	var experience_box := VBoxContainer.new()
	experience_box.custom_minimum_size.x = 250
	heading.add_child(experience_box)
	experience_box.add_child(_label("EXP  %d / %d" % [player.experience, player.get_experience_requirement()], 14))
	var experience_bar := _make_bar(Color(0.78, 0.57, 0.18), 240, 16)
	experience_bar.max_value = player.get_experience_requirement()
	experience_bar.value = player.experience
	experience_box.add_child(experience_bar)

	var equipment_and_stats := HBoxContainer.new()
	equipment_and_stats.add_theme_constant_override("separation", 8)
	modal_content.add_child(equipment_and_stats)
	var left_slots := VBoxContainer.new()
	equipment_and_stats.add_child(left_slots)
	for slot_name in ["Elmo", "Armadura", "Bracelete", "Botas"]:
		left_slots.add_child(_equipment_slot(slot_name, false))

	var preview = CharacterPreviewScript.new()
	preview.name = "CharacterPreview"
	preview.player = player
	preview.custom_minimum_size = Vector2(210, 250)
	equipment_and_stats.add_child(preview)

	var right_slots := VBoxContainer.new()
	equipment_and_stats.add_child(right_slots)
	right_slots.add_child(_equipment_slot("Arma", bool(player.inventory["has_weapon"])))
	for slot_name in ["Escudo", "Colar", "Brincos"]:
		right_slots.add_child(_equipment_slot(slot_name, false))

	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation", 4)
	equipment_and_stats.add_child(stats)
	stats.add_child(_label("STATUS PRINCIPAL", 16))
	inventory_health_label = _label("HP  %d / %d" % [player.health, player.maximum_health], 14)
	stats.add_child(inventory_health_label)
	inventory_mana_label = _label("MP  %d / %d" % [player.mana, player.maximum_mana], 14)
	stats.add_child(inventory_mana_label)
	var attack: Vector2i = player.get_attack_range()
	stats.add_child(_label("Ataque  %d–%d   ·   Defesa  %d" % [attack.x, attack.y, player.get_defense()], 14))
	_render_attributes(stats)
	_render_storage()


func _equipment_slot(slot_name: String, equipped: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(84, 58)
	_style_panel(panel, Color(0.13, 0.10, 0.08, 0.98))
	var style := panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	style.set_content_margin_all(3)
	panel.add_theme_stylebox_override("panel", style)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 0)
	panel.add_child(content)
	var icon = EquipmentDisplayScript.new()
	icon.single_slot_kind = {
		"Elmo": "helmet", "Armadura": "armor", "Bracelete": "bracelet",
		"Botas": "boot", "Arma": "weapon", "Escudo": "shield",
		"Colar": "necklace", "Brincos": "earring",
	}[slot_name]
	icon.single_slot_equipped = equipped
	icon.custom_minimum_size = Vector2(60, 32)
	if slot_name == "Arma" and equipped:
		var weapon_icon := TextureRect.new()
		weapon_icon.texture = ItemData.get_icon(ItemData.DEFAULT_WEAPON)
		weapon_icon.custom_minimum_size = Vector2(60, 32)
		weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(weapon_icon)
	else:
		content.add_child(icon)
	var label := _label("%s%s" % [slot_name, " +%d" % player.inventory["refine_level"] if equipped else ""], 11)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(label)
	panel.tooltip_text = (ItemData.describe(ItemData.DEFAULT_WEAPON, player.inventory["refine_level"]) if player.is_weapon_active() else "%s +%d" % [player.get_weapon_name(), player.inventory["refine_level"]]) if equipped else "%s · equipamento futuro" % slot_name
	return panel


func _render_storage() -> void:
	modal_content.add_child(_label("ARMAZENAMENTO · %d / %d espaços ocupados" % [player.get_storage_slots_used(), player.STORAGE_SLOT_LIMIT], 15))
	modal_content.add_child(_label("Arraste poções para a barra rápida.", 12))
	var columns := 9
	var cell := Vector2(50, 48)
	var gap := 4.0
	var rows := ceili(float(player.STORAGE_SLOT_LIMIT) / columns)
	var storage_grid := Control.new()
	storage_grid.name = "StorageGrid"
	storage_grid.custom_minimum_size = Vector2(columns * (cell.x + gap), rows * (cell.y + gap))
	modal_content.add_child(storage_grid)
	var occupied := {}
	for item in player.storage_items:
		var item_kind: String = item["kind"]
		var span := ItemData.slot_size(item_kind)
		var origin := _find_free_cell(occupied, columns, rows, span)
		if origin.x < 0:
			continue
		for dy in span.y:
			for dx in span.x:
				occupied[Vector2i(origin.x + dx, origin.y + dy)] = true
		var item_button: Button
		if item_kind in ["health", "mana", "stamina", "movement", "attack"]:
			var drag_button = DragDropButtonScript.new()
			drag_button.item_type = item_kind
			drag_button.hud = self
			item_button = drag_button
			item_button.add_theme_font_size_override("font_size", 10)
			item_button.focus_mode = Control.FOCUS_NONE
			item_button.pressed.connect(_on_use_inventory_item.bind(item_kind))
		else:
			item_button = _make_button("", cell, 10)
		if item_kind == "weapon":
			item_button.icon = ItemData.get_icon(ItemData.DEFAULT_WEAPON)
			item_button.expand_icon = true
			item_button.text = ""
			item_button.tooltip_text = ItemData.describe(ItemData.DEFAULT_WEAPON, int(item.get("refine_level", 0)))
		else:
			item_button.text = "%s\n%d" % [_storage_item_icon(item_kind), item["amount"]]
			item_button.tooltip_text = "%s × %d" % [item["name"], item["amount"]]
		_style_slot(item_button, true)
		_place_slot(storage_grid, item_button, origin, span, cell, gap)
	for row in rows:
		for column in columns:
			var position := Vector2i(column, row)
			if occupied.has(position):
				continue
			var empty_button := _make_button("", cell, 10)
			empty_button.disabled = true
			_style_slot(empty_button, false)
			_place_slot(storage_grid, empty_button, position, Vector2i.ONE, cell, gap)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	modal_content.add_child(actions)
	if not player.inventory["has_weapon"]:
		var buy_button := _make_button("COMPRAR ARMA · 250", Vector2(165, 38), 11)
		buy_button.pressed.connect(_on_buy_weapon)
		actions.add_child(buy_button)
	var recycle_button := _make_button("RECICLAR", Vector2(110, 38), 11)
	recycle_button.pressed.connect(_on_recycle)
	actions.add_child(recycle_button)
	var fuse_button := _make_button("FUNDIR ×10", Vector2(110, 38), 11)
	fuse_button.pressed.connect(_on_fuse)
	actions.add_child(fuse_button)
	var gold := _label("◉ %s moedas" % _format_gold(int(player.inventory["gold"])), 13)
	gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(gold)
	modal_content.add_child(_label("ESPAÇOS RÁPIDOS", 13))
	var quick_slot_row := HBoxContainer.new()
	quick_slot_row.name = "QuickSlotPickers"
	quick_slot_row.add_theme_constant_override("separation", 5)
	modal_content.add_child(quick_slot_row)
	var quick_slot_options := ["Vazio", "HP", "MP", "Fôlego", "Movimento", "Ataque"]
	var quick_slot_types := ["empty", "health", "mana", "stamina", "movement", "attack"]
	for slot in range(5):
		var quick_picker := OptionButton.new()
		for option in quick_slot_options:
			quick_picker.add_item(option)
		quick_picker.custom_minimum_size = Vector2(92, 38)
		quick_picker.select(quick_slot_types.find(player.quick_slot_items[slot]))
		quick_picker.item_selected.connect(_on_quick_slot_selected.bind(slot))
		quick_slot_row.add_child(quick_picker)


func _find_free_cell(occupied: Dictionary, columns: int, rows: int, span: Vector2i) -> Vector2i:
	for row in rows - span.y + 1:
		for column in columns - span.x + 1:
			var fits := true
			for dy in span.y:
				for dx in span.x:
					if occupied.has(Vector2i(column + dx, row + dy)):
						fits = false
			if fits:
				return Vector2i(column, row)
	return Vector2i(-1, -1)


func _place_slot(grid: Control, button: Control, origin: Vector2i, span: Vector2i, cell: Vector2, gap: float) -> void:
	button.custom_minimum_size = Vector2(cell.x * span.x + gap * (span.x - 1), cell.y * span.y + gap * (span.y - 1))
	button.size = button.custom_minimum_size
	button.position = Vector2(origin.x * (cell.x + gap), origin.y * (cell.y + gap))
	grid.add_child(button)


func _storage_item_icon(item_kind: String) -> String:
	match item_kind:
		"health":
			return "HP"
		"mana":
			return "MP"
		"stamina":
			return "FO"
		"movement":
			return "VM"
		"attack":
			return "VA"
		"gold":
			return "◉"
		"material":
			return "MT"
		"powder":
			return "PF"
		"protection_scroll":
			return "PP"
		"shared_change_scroll":
			return "PS"
		"weapon":
			return "AR"
	return item_kind.left(2).to_upper()


func _format_gold(amount: int) -> String:
	var value := str(amount)
	var formatted := ""
	while value.length() > 3:
		formatted = "." + value.right(3) + formatted
		value = value.left(value.length() - 3)
	return value + formatted


func _style_slot(button: Button, occupied := true) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.13, 0.1, 0.96) if occupied else Color(0.08, 0.075, 0.07, 0.75)
	style.border_color = Color(0.58, 0.43, 0.22, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("disabled", style)


func _on_use_inventory_item(kind: String) -> void:
	_show_notice(player.use_consumable_type(kind))


func _on_quick_slot_selected(option_index: int, slot: int) -> void:
	var item_types := ["empty", "health", "mana", "stamina", "movement", "attack"]
	player.set_quick_slot(slot, item_types[option_index])


func assign_quick_slot(slot: int, item_type: String) -> void:
	player.set_quick_slot(slot, item_type)
	_show_notice("Espaço rápido atualizado.")


func _render_quests() -> void:
	var region_index := MapData.get_region_index(player.global_position)
	var region: Dictionary = GameData.REGIONS[region_index]
	modal_content.add_child(_label("Região atual: %s" % region["name"], 18))
	modal_content.add_child(_label("Objetivo: derrote criaturas da região para obter XP, moedas e materiais.", 15))
	modal_content.add_child(_label("Nível: %d · XP: %d/%d · Pontos de atributo: %d" % [player.level, player.experience, player.get_experience_requirement(), player.status_points], 15))
	modal_content.add_child(_label("Subchefes e chefes invocam reforços periodicamente quando você se aproxima.", 13))


func _render_map() -> void:
	modal_content.add_child(_label("Vale da Serra · 960 × 1280 · sua posição", 16))
	var map_view = MinimapScript.new()
	map_view.full_map = true
	map_view.player = player
	map_view.map_world = game
	map_view.custom_minimum_size = Vector2(300, 400)
	map_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modal_content.add_child(map_view)
	for region in GameData.REGIONS:
		var level_range: Vector2i = region["levels"]
		modal_content.add_child(_label("%s · níveis %d–%d" % [region["name"], level_range.x, level_range.y], 15))


func _render_forge() -> void:
	var refine_level: int = player.inventory["refine_level"]
	if not player.inventory["has_weapon"]:
		modal_content.add_child(_label("A arma foi perdida. Recicle materiais e obtenha outro equipamento.", 16))
		return
	var equipped_weapon: String = player.get_weapon_name()
	modal_content.add_child(_label("%s +%d → +%d" % [equipped_weapon, refine_level, refine_level + 1], 18))
	if refine_level < 10:
		modal_content.add_child(_label("Chance base: %d%% · Custo: %d moedas" % [GameData.REFINE_CHANCES[refine_level], GameData.REFINE_COSTS[refine_level]], 16))
		modal_content.add_child(_label("Custo adicional: Pó de Forja × 1", 14))
		for material_name in player.get_refine_materials(refine_level):
			var count: int = player.inventory["materials"].get(material_name, 0)
			modal_content.add_child(_label("%s × 1 (você tem %d)" % [material_name, count], 14))
		modal_content.add_child(_label("Falha sem proteção destrói a arma. Pergaminhos: %d" % player.inventory["protection_scroll"], 14))
		protect_toggle = CheckButton.new()
		protect_toggle.text = "Usar Pergaminho de Proteção"
		modal_content.add_child(protect_toggle)
		var refine_button := _make_button("TENTAR REFINAR", Vector2(230, 52), 15)
		refine_button.pressed.connect(_on_attempt_refine)
		modal_content.add_child(refine_button)
	else:
		modal_content.add_child(_label("Refino máximo alcançado! Brilho +10 desbloqueado.", 16))


func _on_class_selected(index: int) -> void:
	player.set_class(GameData.CLASS_NAMES[index])


func _on_weapon_selected(index: int) -> void:
	player.set_weapon_style(index)


func _toggle_doctrine() -> void:
	player.set_doctrine((player.doctrine_index + 1) % 2)


func _on_allocate_stat(attribute: String) -> void:
	player.allocate_stat(attribute)


func _on_cycle_shared(slot: int, use_scroll: bool) -> void:
	player.cycle_shared_skill(slot, use_scroll)


func _on_buy_weapon() -> void:
	_show_notice(player.buy_weapon())


func _on_use_potion() -> void:
	_show_notice(player.use_potion())


func _on_recycle() -> void:
	_show_notice(player.recycle_weapon())


func _on_fuse() -> void:
	_show_notice(player.fuse_materials(MapData.get_region_index(player.global_position)))


func _on_attempt_refine() -> void:
	_show_notice(player.attempt_refine(protect_toggle.button_pressed))
	_queue_panel_refresh()


func _queue_panel_refresh() -> void:
	if not modal.visible or panel_refresh_queued:
		return
	panel_refresh_queued = true
	call_deferred("_render_queued_panel")


func _render_queued_panel() -> void:
	panel_refresh_queued = false
	if modal.visible:
		_render_panel(true)
