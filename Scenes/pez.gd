extends Node2D
## Pez que salta del agua cada cierto tiempo. El nodo se coloca en la superficie.

@export var height := 38.0
@export var reach := 46.0
@export var min_wait := 2.5
@export var max_wait := 8.0

@onready var fish: AnimatedSprite2D = $Pez
@onready var splash: AnimatedSprite2D = $Salpicadura

func _ready() -> void:
	fish.hide()
	splash.hide()
	splash.animation_finished.connect(splash.hide)
	while true:
		await get_tree().create_timer(randf_range(min_wait, max_wait), false).timeout
		await _jump(1.0 if randf() < 0.5 else -1.0)

func _jump(side: float) -> void:
	fish.flip_h = side < 0.0
	fish.show()
	_splash(-side * reach / 2.0)
	var jump := create_tween()
	jump.tween_method(_place.bind(side), 0.0, 1.0, 0.9)
	await jump.finished
	fish.hide()
	_splash(side * reach / 2.0)

func _place(t: float, side: float) -> void:
	fish.position = Vector2(side * reach * (t - 0.5), -height * 4.0 * t * (1.0 - t))
	fish.rotation = side * lerpf(-1.0, 1.0, t)

func _splash(x: float) -> void:
	splash.position.x = x
	splash.show()
	splash.play("default")
