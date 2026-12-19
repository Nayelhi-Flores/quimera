extends Node2D
## Roca que se desprende del techo cuando Kímaira se acerca durante la huida.
## Avisa con polvo antes de caer. Petrificada en el aire sirve de plataforma.
## El nodo se coloca en el techo.

const TRIGGER := 235.0
const WARNING := 0.45
const GRAVITY := 620.0

enum { WAITING, SHAKING, FALLING, BROKEN }

@export var target: Node2D
var armed := false # lo activa la escena al empezar la persecución
var floor_y := 64.0
var state := WAITING
var timer := 0.0
var speed := 0.0
var frozen_left := 0.0

func _ready() -> void:
	$Roca/Dano/Forma.disabled = true

func Freeze(seconds: float) -> void:
	if state != FALLING:
		return
	frozen_left = seconds
	speed = 0.0
	_set_frozen(true)

func _set_frozen(on: bool) -> void:
	$Roca/Dano/Forma.set_deferred("disabled", on)
	$Roca/Plataforma/Forma.set_deferred("disabled", not on)
	$Roca/Imagen.self_modulate = Color(1.7, 2.0, 1.8) if on else Color.WHITE

func _physics_process(delta: float) -> void:
	match state:
		WAITING:
			var gap := global_position.x - target.global_position.x
			if armed and gap > 0.0 and gap < TRIGGER:
				state = SHAKING
				timer = WARNING
				$Polvo.emitting = true
		SHAKING:
			timer -= delta
			$Roca.position.x = sin(timer * 70.0) * 1.5
			if timer <= 0.0:
				state = FALLING
				$Roca.position.x = 0.0
				$Roca/Dano/Forma.set_deferred("disabled", false)
				add_to_group("freezable")
		FALLING:
			if frozen_left > 0.0:
				frozen_left -= delta
				if frozen_left <= 0.0:
					_set_frozen(false)
				return
			speed += GRAVITY * delta
			$Roca.position.y += speed * delta
			$Roca/Imagen.rotation += delta * 1.5
			if $Roca.global_position.y > floor_y - 14.0:
				_break()

func _break() -> void:
	state = BROKEN
	remove_from_group("freezable")
	$Roca/Dano/Forma.set_deferred("disabled", true)
	$Roca/Imagen.hide()
	$Roca/Trozos.emitting = true
	Sfx.Play("aterrizaje", 0.2)
	EventBus.CameraShakeRequested.emit(3.0)
	await get_tree().create_timer(1.5, false).timeout
	queue_free()
