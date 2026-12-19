extends Node2D
## Ballesta fija de los enfrenadores: dispara hacia la izquierda.

const DART := preload("res://Scenes/dardo.tscn")
const INTERVAL := 2.4
@export var target: Node2D
var timer := 0.6

func _physics_process(delta: float) -> void:
	var distance := global_position.x - target.global_position.x
	if distance < 60.0 or distance > 460.0:
		return
	timer -= delta
	if timer <= 0.0:
		timer = INTERVAL
		var dart := DART.instantiate()
		dart.position = position + Vector2(-20, 0)
		get_parent().add_child(dart)

func _draw() -> void:
	draw_rect(Rect2(-4, 0, 8, 24), Color(0.3, 0.2, 0.14))
	draw_rect(Rect2(-20, -3, 34, 6), Color(0.42, 0.28, 0.18))
	draw_arc(Vector2(-4, 0), 15, PI * 0.6, PI * 1.4, 12, Color(0.65, 0.6, 0.5), 3)
