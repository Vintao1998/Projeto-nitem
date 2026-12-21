extends Control

var player: Node
var orb_count := 4


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(player):
		return
	var requirement: float = maxf(float(player.get_experience_requirement()), 1.0)
	var progress := clampf(float(player.experience) / requirement, 0.0, 1.0) * orb_count
	var spacing := size.x / float(orb_count)
	for index in range(orb_count):
		var center := Vector2(spacing * (float(index) + 0.5), size.y * 0.5)
		var radius := minf(13.0, size.y * 0.36)
		var fraction := clampf(progress - float(index), 0.0, 1.0)
		draw_circle(center, radius, Color(0.035, 0.05, 0.055, 0.9))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.7, 0.62, 0.36, 0.9), 4.0, true)
		if fraction > 0.0:
			draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * fraction, 48, Color(1.0, 0.78, 0.24), 4.5, true)
		if fraction >= 1.0:
			draw_circle(center, 4.0, Color(1.0, 0.86, 0.44))
