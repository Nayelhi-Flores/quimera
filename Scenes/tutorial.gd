extends Control
## Enseña los controles como en Celeste: la tecla aparece arriba cuando hace
## falta, espera a que el jugador la use y se va.
## Cada lección es un nodo hijo; su metadato "acciones" dice qué la completa.

const MIN_TIME := 0.6 # para que dé tiempo a leerla
const MAX_TIME := 10.0
const SLIDE := 10.0

var queue: Array[String] = []
var current: Control = null
var frozen := false
var used := false
var shown_for := 0.0
var closing := false
var top := 0.0

func _ready() -> void:
	top = position.y
	modulate.a = 0.0
	for lesson in get_children():
		lesson.hide()

## urgente: pasa delante de las demás. congelar: detiene el juego hasta usarla.
func teach(lesson: String, urgent := false, freeze := false, repeat := false) -> void:
	if queue.has(lesson) or (current != null and current.name == lesson):
		return
	if _learned().has(lesson) and not repeat:
		return
	if freeze:
		queue.clear()
		_dismiss()
		frozen = true
		get_tree().paused = true
	if urgent:
		queue.push_front(lesson)
	else:
		queue.append(lesson)

## No queda ninguna lección en pantalla ni en espera.
func idle() -> bool:
	return current == null and queue.is_empty()

func _learned() -> Array:
	return GameState.Learned

func _dismiss() -> void:
	if current != null:
		current.hide()
	current = null
	modulate.a = 0.0

func _process(delta: float) -> void:
	visible = not DialogueManager.IsActive and not MenuPausa.is_open() and not Mapa.visible
	if not visible:
		return
	if current == null:
		if not queue.is_empty():
			_open(queue.pop_front())
		return
	shown_for += delta
	if closing:
		modulate.a = move_toward(modulate.a, 0.0, delta * 4.0)
		if modulate.a == 0.0:
			_dismiss()
		return
	modulate.a = move_toward(modulate.a, 1.0, delta * 5.0)
	position.y = top - SLIDE * (1.0 - modulate.a)
	closing = (used and shown_for > MIN_TIME) or (shown_for > MAX_TIME and not frozen)

func _open(lesson: String) -> void:
	current = get_node(lesson)
	current.show()
	used = false
	closing = false
	shown_for = 0.0

func _input(event: InputEvent) -> void:
	if current == null or used or not visible or event.is_echo() or shown_for < 0.2:
		return
	if DialogueManager.BlocksInput: # el personaje tampoco atiende todavía
		return
	for action: StringName in current.get_meta("acciones"):
		if event.is_action_pressed(action):
			used = true
			if not _learned().has(String(current.name)):
				_learned().append(String(current.name))
			Sfx.Play("tecla", 0.0)
			if frozen: # la misma pulsación llega ya al personaje
				frozen = false
				get_tree().paused = false
