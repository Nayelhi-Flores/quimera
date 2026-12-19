extends StaticBody2D
## Zarza seca que cierra el camino. No ataca: se quema con el fuego de Kímaira,
## y con ella se aprende a atacar. El nodo se coloca en el suelo.

signal burned

var burning := false

func _ready() -> void:
	$Golpe.area_entered.connect(_on_hit)
	$Fuego.emitting = false

func _on_hit(_area: Area2D) -> void:
	if burning:
		return
	burning = true
	Sfx.Play("quemar", 0.0)
	$Fuego.emitting = true
	burned.emit()
	var ash := create_tween()
	ash.tween_property($Ramas, "modulate", Color(0.12, 0.08, 0.08), 0.5)
	ash.tween_callback(func() -> void: $Forma.set_deferred("disabled", true))
	ash.tween_property($Ramas, "modulate:a", 0.0, 0.5)
	ash.tween_callback(func() -> void: $Fuego.emitting = false)
	ash.tween_interval(0.8)
	ash.tween_callback(queue_free)
