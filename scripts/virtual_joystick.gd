extends Control

signal input_changed(value: Vector2)

@export var joystick_radius := 72.0
@export_range(0.0, 0.5, 0.01) var deadzone := 0.2

var _touch_index := -1
var _touch_origin := Vector2.ZERO
var _value := Vector2.ZERO
var _knob_offset := Vector2.ZERO
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			_touch_index = touch.index
			_begin_touch(touch.position)
			accept_event()
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1
			_active = false
			_set_value(Vector2.ZERO)
			accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_value(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed:
			_touch_index = -2
			_begin_touch(mouse_button.position)
			accept_event()
		elif mouse_button.button_index == MOUSE_BUTTON_LEFT and _touch_index == -2:
			_touch_index = -1
			_active = false
			_set_value(Vector2.ZERO)
			accept_event()
	elif event is InputEventMouseMotion and _touch_index == -2:
		_update_value((event as InputEventMouseMotion).position)
		accept_event()


func _begin_touch(local_position: Vector2) -> void:
	_touch_origin = local_position
	_active = true
	_knob_offset = Vector2.ZERO
	_set_value(Vector2.ZERO)


func _update_value(local_position: Vector2) -> void:
	_knob_offset = (local_position - _touch_origin).limit_length(joystick_radius)
	var strength := _knob_offset.length() / joystick_radius
	if strength <= deadzone:
		_set_value(Vector2.ZERO)
		return
	var scaled_strength := (strength - deadzone) / (1.0 - deadzone)
	_set_value(_knob_offset.normalized() * scaled_strength)


func _set_value(value: Vector2) -> void:
	_value = value.limit_length(1.0)
	if _value == Vector2.ZERO:
		_knob_offset = Vector2.ZERO
	input_changed.emit(_value)
	queue_redraw()


func _draw() -> void:
	var center := _touch_origin if _active else size * 0.5
	draw_circle(center, joystick_radius, Color(0.04, 0.08, 0.09, 0.38))
	draw_arc(center, joystick_radius, 0.0, TAU, 48, Color(0.75, 0.86, 0.9, 0.65), 3.0)
	draw_circle(center + _knob_offset, joystick_radius * 0.42, Color(0.83, 0.9, 0.93, 0.8))
