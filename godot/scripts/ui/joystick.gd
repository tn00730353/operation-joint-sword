class_name Joystick
extends Control
## Floating stick: appears where the left thumb lands.

var value := Vector2.ZERO
var touch := -1
var origin := Vector2.ZERO
var knob := Vector2.ZERO
const R := 130.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func begin(idx: int, p: Vector2) -> void:
	touch = idx
	origin = p
	knob = p
	queue_redraw()

func drag(p: Vector2) -> void:
	var d := p - origin
	if d.length() > R:
		d = d.normalized() * R
	knob = origin + d
	value = d / R
	queue_redraw()

func end() -> void:
	touch = -1
	value = Vector2.ZERO
	queue_redraw()

func _draw() -> void:
	var o := origin if touch >= 0 else Vector2(260, size.y - 250)
	var k := knob if touch >= 0 else o
	var lo := o - global_position
	var lk := k - global_position
	draw_circle(lo, R, Color(0, 0, 0, 0.22))
	draw_arc(lo, R, 0, TAU, 64, Color(1, 1, 1, 0.22), 3.0, true)
	draw_circle(lk, 52, Color(1, 1, 1, 0.28 if touch >= 0 else 0.16))
