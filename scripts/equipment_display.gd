extends Control

var player: Node
var single_slot_kind := ""
var single_slot_equipped := false

const CANVAS_SIZE := Vector2(660, 410)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	if not single_slot_kind.is_empty():
		var color := Color("d7c39a") if single_slot_equipped else Color(0.44, 0.40, 0.34, 0.7)
		_draw_icon(single_slot_kind, CANVAS_SIZE * 0.5, 150.0, color)
		return
	if not is_instance_valid(player):
		return
	draw_set_transform(Vector2.ZERO, 0.0, size / CANVAS_SIZE)
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color("171411"))
	draw_rect(Rect2(5, 5, 650, 400), Color("554735"), false, 2.0)
	draw_rect(Rect2(9, 9, 642, 392), Color("2c2620"), false, 1.0)
	for x in range(-400, 800, 42):
		draw_line(Vector2(x, 8), Vector2(x + 390, 398), Color(0.58, 0.46, 0.32, 0.035), 1.0)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(24, 28), "%s · Nível %d" % [player.current_class, player.level], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("c7b591"))
	draw_string(font, Vector2(480, 28), "EQUIPAMENTO", HORIZONTAL_ALIGNMENT_RIGHT, 155, 14, Color("c7b591"))

	_draw_slot(Rect2(274, 42, 112, 82), "Elmo", "helmet", false)
	_draw_slot(Rect2(80, 130, 120, 116), "Arma", "weapon", bool(player.inventory["has_weapon"]))
	_draw_slot(Rect2(266, 130, 128, 116), "Armadura", "armor", false)
	_draw_slot(Rect2(460, 130, 120, 116), "Escudo", "shield", false)
	_draw_slot(Rect2(80, 254, 120, 68), "Bracelete", "bracelet", false)
	_draw_slot(Rect2(270, 254, 120, 68), "Colar", "necklace", false)
	_draw_slot(Rect2(201, 328, 110, 69), "Brinco direito", "earring", false)
	_draw_slot(Rect2(316, 328, 110, 69), "Brinco esquerdo", "earring", false)
	_draw_slot(Rect2(460, 254, 120, 143), "Bota", "boot", false)


func _draw_slot(rect: Rect2, title: String, kind: String, equipped: bool) -> void:
	var border := Color("a88956") if equipped else Color("695b4a")
	draw_rect(rect, Color("0d0c0b"))
	draw_rect(rect, border, false, 2.0)
	draw_rect(rect.grow(-4.0), Color("393027"), false, 1.0)
	var label_y := rect.end.y - 20.0
	draw_rect(Rect2(rect.position.x + 3, label_y, rect.size.x - 6, 17), Color("26211c"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(rect.position.x, label_y + 13), title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color("eadfc9"))
	var icon_center := Vector2(rect.get_center().x, (rect.position.y + label_y) * 0.5)
	var icon_scale := minf(rect.size.x * 0.30, (rect.size.y - 24.0) * 0.42)
	var color := Color("d7c39a") if equipped else Color(0.44, 0.40, 0.34, 0.45)
	_draw_icon(kind, icon_center, icon_scale, color)
	if equipped:
		draw_string(font, Vector2(rect.position.x + 6, rect.position.y + 16), "+%d" % int(player.inventory["refine_level"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e3b959"))


func _draw_icon(kind: String, center: Vector2, scale_value: float, color: Color) -> void:
	draw_set_transform(center * (size / CANVAS_SIZE), 0.0, Vector2(scale_value, scale_value) * (size / CANVAS_SIZE))
	# All drawings below use the same normalized coordinate system.
	match kind:
		"weapon":
			draw_colored_polygon(PackedVector2Array([Vector2(-0.15, 0.35), Vector2(0.42, -0.75), Vector2(0.62, -0.95), Vector2(0.58, -0.62), Vector2(0.02, 0.43)]), color)
			draw_line(Vector2(-0.4, 0.25), Vector2(0.24, 0.57), color, 0.10)
			draw_line(Vector2(-0.08, 0.41), Vector2(-0.35, 0.92), color, 0.12)
			draw_circle(Vector2(-0.36, 0.93), 0.10, color)
		"helmet":
			draw_colored_polygon(PackedVector2Array([Vector2(-0.65, 0.55), Vector2(-0.6, -0.3), Vector2(0, -0.85), Vector2(0.6, -0.3), Vector2(0.65, 0.55), Vector2(0.18, 0.35), Vector2(0, 0.7), Vector2(-0.18, 0.35)]), color)
			draw_line(Vector2(-0.52, 0), Vector2(0.52, 0), Color("171411"), 0.12)
		"armor":
			draw_colored_polygon(PackedVector2Array([Vector2(-0.7, -0.55), Vector2(-0.28, -0.8), Vector2(0, -0.55), Vector2(0.28, -0.8), Vector2(0.7, -0.55), Vector2(0.5, 0), Vector2(0.45, 0.8), Vector2(-0.45, 0.8), Vector2(-0.5, 0)]), color)
			draw_line(Vector2(-0.4, 0.3), Vector2(0.4, 0.3), Color("171411"), 0.08)
		"shield":
			draw_colored_polygon(PackedVector2Array([Vector2(-0.65, -0.7), Vector2(0, -0.85), Vector2(0.65, -0.7), Vector2(0.58, 0.25), Vector2(0, 0.85), Vector2(-0.58, 0.25)]), color)
		"bracelet":
			draw_arc(Vector2.ZERO, 0.6, 0.0, TAU, 32, color, 0.18, true)
		"necklace":
			draw_arc(Vector2(0, -0.5), 0.75, 0.2, PI - 0.2, 32, color, 0.09, true)
			draw_circle(Vector2(0, 0.3), 0.2, color)
		"earring":
			draw_arc(Vector2(0, -0.4), 0.22, 0.0, TAU, 20, color, 0.09, true)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -0.12), Vector2(0.3, 0.35), Vector2(0, 0.8), Vector2(-0.3, 0.35)]), color)
		"boot":
			draw_colored_polygon(PackedVector2Array([Vector2(-0.45, -0.8), Vector2(0.25, -0.8), Vector2(0.3, 0.25), Vector2(0.65, 0.45), Vector2(0.65, 0.75), Vector2(-0.5, 0.75)]), color)
	draw_set_transform(Vector2.ZERO, 0.0, size / CANVAS_SIZE)
