extends Node2D
## Virote de la Orden. Petrificado queda suspendido como plataforma.

const SPEED := 150.0
var frozen_left := 0.0
var travelled := 0.0

func _ready() -> void:
	add_to_group("freezable")

func Freeze(seconds: float) -> void:
	frozen_left = seconds
	_apply(true)

func _apply(frozen: bool) -> void:
	$Dano/Forma.set_deferred("disabled", frozen)
	$Plataforma/Forma.set_deferred("disabled", not frozen)
	queue_redraw()

func _physics_process(delta: float) -> void:
	if frozen_left > 0.0:
		frozen_left -= delta
		if frozen_left <= 0.0:
			_apply(false)
		return
	position.x -= SPEED * delta
	travelled += SPEED * delta
	if travelled > 620.0:
		queue_free()

func _draw() -> void:
	var wood := Color(0.6, 0.63, 0.6) if frozen_left > 0.0 else Color(0.55, 0.36, 0.2)
	var tip := Color(0.75, 0.78, 0.75) if frozen_left > 0.0 else Color(1.0, 0.7, 0.3)
	draw_rect(Rect2(-14, -2, 30, 4), wood)
	draw_colored_polygon(PackedVector2Array([Vector2(-22, 0), Vector2(-12, -5), Vector2(-12, 5)]), tip)
	draw_rect(Rect2(12, -5, 6, 10), wood.lightened(0.3))
