extends Node2D
## Chorro de agua y vapor que brota de un foso. La Mirada de piedra lo
## convierte durante unos segundos en un puente sólido.

const WIDTH := 224.0
const HEIGHT := 150.0

## Cierra el paso también por el este, para los que se cruzan en los dos sentidos.
@export var ambos_lados := false

@onready var damage_shape: CollisionShape2D = $Dano/Forma
@onready var wall_shape: CollisionShape2D = $Muro/Forma
@onready var bridge_shape: CollisionShape2D = $Puente/Forma
var east_shape: CollisionShape2D = null
var frozen_left := 0.0
var time := 0.0

func _ready() -> void:
	add_to_group("freezable")
	if ambos_lados:
		$Muro.position.x = -126.0 # algo más afuera: acercarse a mirar no quema
		var east := $Muro.duplicate()
		east.name = "MuroEste"
		east.position.x = 126.0
		add_child(east)
		east_shape = east.get_node("Forma")
	_apply(false)

func is_frozen() -> bool:
	return frozen_left > 0.0

func Freeze(seconds: float) -> void:
	frozen_left = seconds
	_apply(true)

func _apply(frozen: bool) -> void:
	damage_shape.set_deferred("disabled", frozen)
	wall_shape.set_deferred("disabled", frozen)
	if east_shape != null:
		east_shape.set_deferred("disabled", frozen)
	bridge_shape.set_deferred("disabled", not frozen)
	$Vapor.emitting = not frozen
	queue_redraw()

func _physics_process(delta: float) -> void:
	if frozen_left > 0.0:
		frozen_left -= delta
		if frozen_left <= 0.0:
			_apply(false)
	else:
		time += delta
	queue_redraw()

func _draw() -> void:
	var frozen := is_frozen()
	var columns := 14 if frozen else 56
	var step := WIDTH / columns
	for i in columns:
		var x := -WIDTH / 2.0 + i * step
		if frozen:
			# Parpadea en el último segundo: avisa de que el puente se deshace
			var warn := frozen_left < 1.0 and fmod(frozen_left, 0.2) < 0.1
			var grey := Color(0.75, 0.7, 0.55) if warn else Color(0.55, 0.58, 0.56)
			draw_rect(Rect2(x, 0, step, 140), grey.darkened(0.12 * (i % 3)))
			draw_rect(Rect2(x, 0, step, 3), grey.lightened(0.35))
		else:
			# Surtidor: más alto en el centro, con hilos de agua que suben y espuma arriba
			var side := absf(i + 0.5 - columns / 2.0) / (columns / 2.0)
			var swell := 0.09 * sin(time * 6.0 + i * 0.35) + 0.06 * sin(time * 11.0 - i * 0.9)
			var top := snappedf(HEIGHT * (0.92 - 0.3 * side * side + swell), 2.0)
			var glow := 0.5 + 0.5 * sin(i * 2.4 + sin(i * 0.7) * 3.0)
			draw_rect(Rect2(x, -top, step, top + 140), Color(0.2, 0.45, 0.62, 0.6).lerp(Color(0.5, 0.8, 0.92, 0.75), glow))
			for k in 3:
				var rise := fposmod(time * (150.0 + 25.0 * (i % 4)) + i * 37.0 + k * 55.0, top)
				draw_rect(Rect2(x, -snappedf(rise, 2.0), step, 10), Color(0.85, 0.96, 1.0, 0.35))
			var foam := 5.0 + 4.0 * (i * 7 % 3)
			draw_rect(Rect2(x, -top, step, foam), Color(0.92, 0.98, 1.0, 0.85))
			draw_rect(Rect2(x, -top + foam, step, foam), Color(0.85, 0.95, 1.0, 0.35))
