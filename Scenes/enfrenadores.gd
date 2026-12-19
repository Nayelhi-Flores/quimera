extends Node2D
## Cuadrilla de la Orden con antorchas: persigue a Kímaira por la gruta.

const BASE_SPEED := 125.0
@export var target: Node2D
var pits: Array = []
var ground := Callable() # altura del suelo en x; la da la escena
var chasing := false
var stone := false
var frozen_left := 0.0
var runners: Array[AnimatedSprite2D] = []

# Misma interfaz que EnemyBase para el HUD; la cuadrilla no tiene vida propia
var Health: Node = null
var InCombat: bool:
	get: return chasing and not stone and target.is_in_group("player")

func _ready() -> void:
	for runner: AnimatedSprite2D in $Cuadrilla.get_children():
		runners.append(runner)
		var torch := $Antorcha.duplicate()
		torch.position = Vector2(12, -2)
		torch.show()
		runner.add_child(torch)
	$Antorcha.hide()
	$Dano.hide()
	add_to_group("freezable")
	add_to_group("enemies")
	stop()

func start_chase(from_x: float) -> void:
	global_position.x = from_x
	chasing = true
	show()
	$Dano/Forma.set_deferred("disabled", false)

func stop() -> void:
	chasing = false
	hide()
	$Dano/Forma.set_deferred("disabled", true)

func Freeze(seconds: float) -> void:
	if chasing:
		frozen_left = seconds
		$Dano/Forma.set_deferred("disabled", true)
		_tint(true)

## Los ojos de Medusa: para siempre.
func turn_to_stone() -> void:
	stone = true
	_tint(true)
	var look := ShaderMaterial.new()
	look.shader = preload("res://Assets/Shaders/piedra.gdshader")
	for runner in runners:
		runner.self_modulate = Color.WHITE
		runner.material = look
		runner.get_child(0).hide()

func _tint(frozen: bool) -> void:
	for runner in runners:
		runner.self_modulate = Color(2.4, 3.2, 3.4) if frozen else Color.WHITE
		if frozen:
			runner.pause()
		else:
			runner.play("run")

func _physics_process(delta: float) -> void:
	for runner in runners:
		var x := runner.global_position.x
		var rise: float = ground.call(x) - global_position.y if ground.is_valid() else 0.0
		runner.position.y = move_toward(runner.position.y, rise - 41.0 - _hop(x), 300.0 * delta)
	if stone or not chasing:
		return
	if frozen_left > 0.0:
		frozen_left -= delta
		if frozen_left <= 0.0:
			_tint(false)
			$Dano/Forma.set_deferred("disabled", false)
		return
	var gap := target.global_position.x - global_position.x
	if gap < 30.0:
		global_position.x -= 260.0 # ya golpearon: se reagrupan y dan otra oportunidad
		return
	# Si Kímaira se aleja aprietan el paso; nunca desaparecen del todo
	global_position.x += (BASE_SPEED + maxf(0.0, gap - 280.0) * 0.8) * delta

## Saltan los fosos en lugar de caminar por el aire.
func _hop(x: float) -> float:
	for pit in pits:
		if x > pit.x and x < pit.y:
			return sin((x - pit.x) / (pit.y - pit.x) * PI) * 60.0
	return 0.0
