extends Area2D
## Fogata: punto de control que restaura la salud de Kímaira.

signal rested

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	var health = body.get_node("HealthComponent")
	if health.CurrentHealth <= 0:
		return
	health.Heal(health.MaxHealth)
	Sfx.Play("descanso", 0.0)
	# Reaparecer de pie a la altura del fuego, sin hundirse en el suelo
	GameState.SetCheckpoint(global_position + Vector2(0, -24))
	var tween := create_tween()
	tween.tween_property($PointLight2D, "energy", 2.2, 0.15)
	tween.tween_property($PointLight2D, "energy", 1.0, 0.6)
	rested.emit()
