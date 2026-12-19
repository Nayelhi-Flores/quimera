extends Node2D
## Carro cubierto de la Orden. Se lleva a Medusa hacia el agua y está a punto de
## pasar sobre Kímaira: la Mirada lo detiene un instante y después sigue su camino.
## El nodo se coloca en el suelo.

signal petrified
signal gone

const SPEED := 120.0
const WHEEL_RADIUS := 21.0
const SHORE_X := 10112.0
const SHORE_Y := 96.0
const LEAVE_SPEED := 170.0
const RUN := 900.0 # si nadie lo detiene, vuelve a intentarlo
const LEAVE_RUN := 1250.0 # hasta quedar fuera de la pantalla
const STONE := preload("res://Assets/Shaders/piedra.gdshader")

@onready var wheels: Array[Sprite2D] = [$RuedaTrasera, $RuedaDelantera]
var rolling := false
var leaving := false
var start := Vector2.ZERO
var last_x := 0.0

func _ready() -> void:
	start = global_position
	last_x = start.x
	$Dano/Forma.disabled = true
	hide()

func launch() -> void:
	show()
	global_position = start
	last_x = start.x
	rolling = true
	$Dano/Forma.set_deferred("disabled", false)
	add_to_group("freezable")

func Freeze(_seconds: float) -> void:
	if not rolling or leaving:
		return
	rolling = false
	$Dano/Forma.set_deferred("disabled", true)
	_set_stone(true)
	petrified.emit()

## La piedra se deshace y el carro se aleja hasta salir de la pantalla.
func leave() -> void:
	_set_stone(false)
	leaving = true
	rolling = true

func _set_stone(on: bool) -> void:
	var stone: ShaderMaterial = null
	if on:
		stone = ShaderMaterial.new()
		stone.shader = STONE
	for part: Sprite2D in [$Caja, $RuedaTrasera, $RuedaDelantera]:
		part.material = stone

func _physics_process(delta: float) -> void:
	if rolling:
		global_position.x += (LEAVE_SPEED if leaving else SPEED) * delta
		var ground := SHORE_Y if global_position.x > SHORE_X else start.y
		global_position.y = move_toward(global_position.y, ground, 90.0 * delta)
		$Caja.position.y = -52.0 - absf(sin(global_position.x * 0.12)) * 1.5
		if global_position.x > start.x + (LEAVE_RUN if leaving else RUN):
			if leaving:
				rolling = false
				hide()
				gone.emit()
			else:
				global_position = start
				last_x = start.x
	# También giran cuando lo mueve la cinemática
	for wheel in wheels:
		wheel.rotation += (global_position.x - last_x) / WHEEL_RADIUS
	last_x = global_position.x
