extends Button

var item_type := ""
var quick_slot_index := -1
var hud: Node


func _get_drag_data(_at_position: Vector2) -> Variant:
	if item_type not in ["health", "mana", "stamina", "movement", "attack"]:
		return null
	var preview := Label.new()
	preview.text = item_type.to_upper()
	preview.add_theme_font_size_override("font_size", 14)
	preview.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	set_drag_preview(preview)
	return {"item_type": item_type}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if quick_slot_index < 0 or not data is Dictionary:
		return false
	return str(data.get("item_type", "")) in ["health", "mana", "stamina", "movement", "attack"]


func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(at_position, data):
		return
	if is_instance_valid(hud) and hud.has_method("assign_quick_slot"):
		hud.assign_quick_slot(quick_slot_index, str(data["item_type"]))
