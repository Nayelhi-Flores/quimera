extends CanvasLayer
## Menú de pausa (Esc). Es un autoload: funciona en cualquier escena.

@onready var continue_button: Button = $Centro/Caja/Margen/Lista/Continuar
@onready var retry_button: Button = $Centro/Caja/Margen/Lista/Fogata
@onready var quit_button: Button = $Centro/Caja/Margen/Lista/Salir
@onready var volume: HSlider = $Centro/Caja/Margen/Lista/Volumen/Barra
var was_paused := false # un diálogo o una lección ya tenían el juego detenido
var sure := false

func _ready() -> void:
	hide()
	continue_button.pressed.connect(close)
	retry_button.pressed.connect(_retry)
	quit_button.pressed.connect(_quit)
	volume.value_changed.connect(_set_volume)

func is_open() -> bool:
	return visible

func _death_screen() -> bool:
	var hud := get_tree().get_first_node_in_group("hud")
	return hud != null and hud.death.visible

func open() -> void:
	was_paused = get_tree().paused
	get_tree().paused = true
	_ask_again(false)
	retry_button.text = "Volver a la última fogata" if GameState.HasCheckpoint else "Reiniciar el canto"
	show()
	continue_button.grab_focus()

func close() -> void:
	hide()
	get_tree().paused = was_paused

func _retry() -> void:
	was_paused = false
	DialogueManager.Cancel()
	close()
	get_tree().reload_current_scene()

## Aún no hay partida guardada: salir pide una segunda pulsación.
func _quit() -> void:
	if sure:
		get_tree().quit()
	_ask_again(true)

func _ask_again(value: bool) -> void:
	sure = value
	quit_button.text = "¿Seguro? Perderás tu avance" if sure else "Salir del juego"

func _set_volume(value: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(value))
	AudioServer.set_bus_mute(0, value == 0.0)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if visible:
			close()
		elif not _death_screen():
			open()
	elif visible and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled() # que no avance el diálogo de debajo

## El puntero solo se ve cuando hay algo que pulsar.
func _process(_delta: float) -> void:
	var pointer := visible or _death_screen()
	var mode := Input.MOUSE_MODE_VISIBLE if pointer else Input.MOUSE_MODE_CONFINED_HIDDEN
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode
