extends Node2D
## Cepo de la Orden: se cierra al pisarlo y se rearma al rato. Se salta por encima.

const REARM := 3.0
var closed_left := 0.0

func _ready() -> void:
	$Sensor.body_entered.connect(_snap)

func _snap(_body: Node2D) -> void:
	if closed_left > 0.0:
		return
	closed_left = REARM
	Sfx.Play("golpe", 0.2)
	queue_redraw()
	await get_tree().create_timer(0.1, false).timeout
	$Dano/Forma.set_deferred("disabled", true)

func _physics_process(delta: float) -> void:
	if closed_left <= 0.0:
		return
	closed_left -= delta
	if closed_left <= 0.0:
		$Dano/Forma.set_deferred("disabled", false)
		queue_redraw()

func _draw() -> void:
	var iron := Color(0.62, 0.6, 0.62)
	var dark := Color(0.2, 0.18, 0.2)
	var lift := 15.0 if closed_left > 0.0 else 6.0
	var reach := 5.0 if closed_left > 0.0 else 15.0
	draw_rect(Rect2(-15, -3, 30, 3), dark)
	for side: float in [-1.0, 1.0]:
		draw_line(Vector2(side * 13, -2), Vector2(side * reach, -lift), iron, 3)
		for i in 3: # dientes
			var tooth := Vector2(side * 13, -3).lerp(Vector2(side * reach, -lift), (i + 1) / 3.0)
			draw_line(tooth, tooth + Vector2(-side * 4, -3), iron.lightened(0.3), 2)
	draw_rect(Rect2(-3, -5, 6, 3), Color(0.8, 0.65, 0.3)) # el oro es de la Orden
