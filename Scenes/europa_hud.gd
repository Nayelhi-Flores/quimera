extends CanvasLayer

@onready var death: ColorRect = $Death
@onready var retry_button: TextureButton = $Death/Center/Stack/Restart
var restarting := false

const BAR_LINGER := 1.5
var player_health: Node = null:
	set(value):
		player_health = value
		$Ataques.follow(value.get_parent())
var foe: Node2D = null
var player_linger := 0.0
var foe_linger := 0.0

func _ready() -> void:
	add_to_group("hud")
	for panel in get_children():
		if panel != death and panel is Control:
			_ignore_mouse(panel)
	$Top/Quimera.modulate.a = 0.0
	$Top/Jefe.modulate.a = 0.0
	retry_button.pressed.connect(_restart)
	for icon in get_tree().get_nodes_in_group("control_icons"):
		icon.texture = icon.texture.duplicate()

## El clic derecho es atacar: ningún adorno del HUD debe quedárselo.
func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control:
			_ignore_mouse(child)

## Las barras de vida solo se ven en combate: cuando un enemigo persigue a
## Kímaira. Al terminar se mantienen un instante y se desvanecen.
func _process(delta: float) -> void:
	var fighting := false
	var nearest: Node2D = null
	var best := INF
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not enemy.InCombat:
			continue
		fighting = true
		if enemy.Health == null or player_health == null:
			continue
		var distance: float = enemy.global_position.distance_to(player_health.get_parent().global_position)
		if distance < best:
			best = distance
			nearest = enemy
	if nearest != null:
		foe = nearest
		$Top/Jefe/Name.text = foe.DisplayName
	if is_instance_valid(player_health):
		_fill($Top/Quimera, player_health)
	if is_instance_valid(foe):
		_fill($Top/Jefe, foe.Health)

	player_linger = BAR_LINGER if fighting else player_linger - delta
	foe_linger = BAR_LINGER if nearest != null else foe_linger - delta
	_fade($Top/Quimera, player_linger > 0.0, delta)
	_fade($Top/Jefe, foe_linger > 0.0, delta)

func _fill(row: Control, health: Node) -> void:
	row.get_node("Bar").set_health(health.CurrentHealth, health.MaxHealth)
	row.get_node("Count").text = "%d/%d" % [health.CurrentHealth, health.MaxHealth]

## Transparente en vez de oculto: así las piezas no se mueven de sitio.
func _fade(row: Control, shown: bool, delta: float) -> void:
	row.modulate.a = move_toward(row.modulate.a, 1.0 if shown else 0.0, delta * 5.0)

func hide_pieces() -> void:
	$Top/Piezas.modulate.a = 0.0

## Muestra la tecla de una acción nueva hasta que el jugador la usa (ver tutorial.gd).
func teach(lesson: String, urgent := false, freeze := false, repeat := false) -> void:
	$Tutorial.teach(lesson, urgent, freeze, repeat)

## Rótulo de entrada al nivel.
func show_title(canto: String, title: String) -> void:
	$Titulo/Canto.text = canto
	$Titulo/Nombre.text = title
	var tween := create_tween()
	tween.tween_property($Titulo, "modulate:a", 1.0, 0.8).set_delay(0.6)
	tween.tween_property($Titulo, "modulate:a", 0.0, 0.8).set_delay(2.0)
	await tween.finished

func update_pieces(value: int, total: int) -> void:
	$Top/Piezas/Count.text = "%d/%d" % [value, total]

func set_objective(message: String, interact: bool) -> void:
	$Objective/Hint.text = message
	$Objective/Key.visible = interact

func show_death() -> void:
	death.show()
	Sfx.Play("caida", 0.0)
	retry_button.grab_focus()

func _input(event: InputEvent) -> void:
	if death.visible:
		if event.is_action_pressed("restart_level"):
			_restart()
		return
	for icon in get_tree().get_nodes_in_group("control_icons"):
		var action: StringName = icon.get_meta("action")
		if event.is_action(action):
			var atlas := icon.texture as AtlasTexture
			atlas.region.position.x = 32 if Input.is_action_pressed(action) else 0

func _restart() -> void:
	if restarting or not death.visible:
		return
	restarting = true
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()
