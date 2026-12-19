extends Node2D
## Canto I — El valle y el Jinete.
## El valle es el centro del mapa: al oeste, la ribera que viene del Egeo; al este, el
## camino que sale de Grecia hacia el resto de Europa (Asturias). Los dos están cerrados
## por géiseres que solo cruza la Mirada de piedra.

const NEXT_SCENE := "res://Scenes/canto2_gruta.tscn"
const HUNT_START_X := 5922.0
const HUNT_END_X := 6372.0
const ARENA_X := 10940.0
const ARENA_LEFT := 10880.0
const ARENA_RIGHT := 11750.0
const HUNT_TINT := Color(0.78, 0.6, 0.56)
const EAST_START_X := 12300.0
const EAST_END_X := 14300.0
const EAST_TINT := Color(1.0, 0.82, 0.66) # la luz cálida del camino que sale del valle
const PIT_HALF := 112.0
const PIT_Y := 92.0 # por debajo ya es el lecho del río
const MAP_LESSON_X := 1300.0

const MEMORY_TITLE := "«Kímaira · Licia, de pequeña»"
const LION := "Kímaira (LEÓN)"
const GOAT := "Kímaira (CABRA)"
const DRAGON := "Kímaira (DRAGÓN)"
const NAYADE := "Náyade"
const RIDER := "Belerofonte"

@onready var player: CharacterBody2D = $Player
@onready var boss: CharacterBody2D = $Belerofonte
@onready var guide: AnimatedSprite2D = $Fantasma
@onready var monument: AnimatedSprite2D = $Monumento
@onready var nayade: AnimatedSprite2D = $Caceria/Nayade
@onready var gate: Node2D = $CercoCerrado
@onready var music: AudioStreamPlayer = $Musica
@onready var hud = $HUD
var safe_position := Vector2.ZERO
var returned := false # ya pasó el canto II: el valle se recorre libremente
var remaining: Array[Node] = []
var total := 0
var guiding := false
var restored := false
var nayade_done := false
var boss_started := false
var cutscene := false
var ended := false
var elapsed := 0.0
var last_message := ""
var home_position := Vector2.ZERO

func _ready() -> void:
	GameState.EnterRegion("licia")
	Mapa.apuntar($Fogatas, $Chorros)
	home_position = guide.global_position
	var health = player.get_node("HealthComponent")
	health.Died.connect(end_run)
	boss.HalfHealthReached.connect(_on_boss_half_health)
	hud.player_health = health

	total = $Piezas.get_child_count()
	_restore_progress()
	for piece in remaining:
		piece.body_entered.connect(_on_piece_entered.bind(piece))
	hud.update_pieces(_collected(), total)
	monument.play("piezas_%d" % _collected())
	_update_atmosphere()
	_update_objective()

	var stream := music.stream as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	if not nayade_done: # el grito de la arpía la corta para siempre
		music.play()
	DialogueManager.FadeScreen(0.0, 1.0)
	if GameState.HasCheckpoint:
		return
	await hud.show_title("Canto I", "El valle y el Jinete")
	hud.teach("Mover")
	hud.teach("Saltar")

## Tras morir se vuelve a la última fogata conservando lo ya vivido.
func _restore_progress() -> void:
	var progress: Dictionary = GameState.Progress
	var taken: Array = progress.get("piezas", [])
	for piece in $Piezas.get_children():
		if taken.has(String(piece.name)):
			piece.queue_free()
		else:
			remaining.append(piece)
	for bush in $Zarzas.get_children():
		if progress.get("zarzas", []).has(String(bush.name)):
			bush.queue_free()
		else:
			bush.burned.connect(_on_bush_burned.bind(String(bush.name)))
	guiding = progress.get("guiding", false)
	restored = progress.get("restored", false)
	nayade_done = progress.get("nayade_done", false)
	returned = progress.get("boss_done", false)
	if restored:
		_open_gate()
		hud.hide_pieces()
	if returned:
		boss_started = true
		boss.queue_free()
		guide.hide()
		$Arena/MuroEste/Forma.set_deferred("disabled", true)
	if GameState.HasCheckpoint:
		player.global_position = GameState.CheckpointPosition
		$GameCamera.global_position.x = player.global_position.x
		guide.global_position = player.global_position + Vector2(-40, -40)
	safe_position = player.global_position

func _remember(key: String, value: Variant) -> void:
	GameState.Progress[key] = value

func _collected() -> int:
	return total - remaining.size()

func _line(speaker: String, text: String, memory_title := "") -> Dictionary:
	return {"speaker": speaker, "text": text, "is_memory": memory_title != "", "memory_title": memory_title}

func _say(lines: Array) -> void:
	DialogueManager.PlayLines(lines)
	await DialogueManager.DialogueFinished

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _on_piece_entered(body: Node, piece: Area2D) -> void:
	if ended or body != player or not remaining.has(piece):
		return
	remaining.erase(piece)
	var taken: Array = GameState.Progress.get("piezas", [])
	taken.append(String(piece.name))
	_remember("piezas", taken)
	piece.hide()
	Sfx.Play("pieza", 0.0)
	piece.queue_free()
	hud.update_pieces(_collected(), total)
	monument.play("piezas_%d" % _collected())
	_update_objective()

func _unhandled_input(event: InputEvent) -> void:
	if ended or cutscene or DialogueManager.BlocksInput or not event.is_action_pressed("interact"):
		return
	if near_monument() and remaining.is_empty() and not restored:
		_play_memory()
	elif restored and not nayade_done and near_nayade():
		_play_nayade()
	elif not guiding and near_guide():
		guiding = true
		_remember("guiding", true)
	_update_objective()

func _on_bush_burned(bush: String) -> void:
	var done: Array = GameState.Progress.get("zarzas", [])
	done.append(bush)
	_remember("zarzas", done)

func near_bush() -> bool:
	for bush in $Zarzas.get_children():
		if not bush.burning and absf(player.global_position.x - bush.global_position.x) < 130.0:
			return true
	return false

## Caer al río bajo un géiser devuelve a la orilla, como en la gruta.
func _check_pit() -> void:
	var here := player.global_position
	if here.y > PIT_Y:
		player.global_position = safe_position
		player.velocity = Vector2.ZERO
		player.get_node("HealthComponent").TakeDamage(15)
		return
	if not player.is_on_floor():
		return
	for jet in $Chorros.get_children():
		if absf(here.x - jet.global_position.x) < PIT_HALF + 60.0:
			return
	safe_position = here

func near_jet() -> bool:
	for jet in $Chorros.get_children():
		if absf(player.global_position.x - jet.global_position.x) < 260.0:
			return true
	return false

func near_guide() -> bool:
	return player.global_position.distance_to(guide.global_position) < 70

func near_monument() -> bool:
	return player.global_position.distance_to(monument.global_position) < 65

func near_nayade() -> bool:
	return absf(player.global_position.x - nayade.global_position.x) < 70

func _physics_process(delta: float) -> void:
	if ended:
		return
	if player.global_position.y > 420:
		var health = player.get_node("HealthComponent")
		health.TakeDamage(health.MaxHealth)
		return
	elapsed += delta
	_update_atmosphere()
	_move_guide(delta)
	_check_pit()
	if not cutscene:
		if near_bush():
			hud.teach("Atacar", true)
		if player.global_position.x > MAP_LESSON_X:
			hud.teach("Mapa")
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.InCombat and player.global_position.distance_to(enemy.global_position) < 200.0:
				hud.teach("Atacar", true)
		if restored and not nayade_done and player.global_position.x > nayade.global_position.x:
			_play_nayade() # nadie pasa de largo
		elif nayade_done and not boss_started and player.global_position.x > ARENA_X:
			_start_boss()
	_update_objective()

func _move_guide(delta: float) -> void:
	guide.visible = not boss_started
	var destination := home_position
	if guiding:
		if not remaining.is_empty():
			destination = remaining[0].global_position + Vector2(0, -24)
		elif not restored:
			destination = monument.global_position + Vector2(0, -36)
		elif not nayade_done:
			destination = nayade.global_position + Vector2(0, -50)
		else:
			destination = Vector2(ARENA_X, -20)
		# Stay within sight even when the next destination is across the level.
		destination.x = clampf(destination.x, player.global_position.x - 92, player.global_position.x + 92)
	destination.y += sin(elapsed * 3) * 3
	guide.global_position = guide.global_position.move_toward(destination, delta * 220)

## 1.2: el aire se enrojece y se llena de humo al acercarse a la cacería.
func _update_atmosphere() -> void:
	var weight := smoothstep(HUNT_START_X, HUNT_END_X, player.global_position.x)
	var east := smoothstep(EAST_START_X, EAST_END_X, player.global_position.x)
	$Atmosfera.color = Color.WHITE.lerp(HUNT_TINT, weight).lerp(EAST_TINT, east)

func _open_gate() -> void:
	gate.hide()
	gate.get_node("Muro/Forma").set_deferred("disabled", true)

# 1.1a — La piedra tibia
func _play_memory() -> void:
	cutscene = true
	await _say([
		_line("Equidna", "Bueno, al menos nos sirve para escribir.", MEMORY_TITLE),
		_line("Equidna", "Si despiertas y no me ves, espérame aquí. Yo sé volver.", MEMORY_TITLE),
		_line(GOAT, "Huele raro. A metal."),
		_line(DRAGON, "Huele a hombres. Es lo mismo."),
		_line(LION, "Que vengan. Este valle ya era mío antes de que ellos tuvieran nombre."),
	])
	restored = true
	guiding = true
	_remember("restored", true)
	_remember("guiding", true)
	# Recordar también cura: vuelve toda la vida
	var health = player.get_node("HealthComponent")
	health.Heal(health.MaxHealth)
	Sfx.Play("descanso", 0.0)
	hud.hide_pieces()
	_open_gate()
	cutscene = false

# 1.2 — La cacería
func _play_nayade() -> void:
	cutscene = true
	await _say([
		_line(NAYADE + " (herida)", "Se llevaron a los del río. No los mataron, se los llevaron vivos."),
		_line(GOAT, "¿A dónde?"),
		_line(NAYADE, "No lo sé. Les pusieron una brida de oro en la boca y dejaron de gritar."),
	])
	music.stop()
	$Grito.play()
	EventBus.CameraShakeRequested.emit(6.0)
	await _say([_line("Arpía", "¡Viene uno! ¡Viene solo, y no necesita a nadie más!")])
	nayade_done = true
	_remember("nayade_done", true)
	cutscene = false

# 1.3 — El Jinete, fase 1
func _start_boss() -> void:
	cutscene = true
	boss_started = true
	$Arena/MuroOeste/Forma.set_deferred("disabled", false)
	await _say([
		_line(RIDER, "Hija de Tifón. Te dejé para el final. Tómalo como un cumplido."),
		_line(LION, "Bájate del caballo y repítelo."),
		_line(RIDER, "Ya me bajé."),
	])
	boss.StartFight(player)
	cutscene = false

# 1.3 — Fase 2: la derrota está escrita
func _on_boss_half_health() -> void:
	if ended:
		return
	cutscene = true
	player.ControlsLocked = true
	await _wait(0.5)

	var side := -1.0 if player.global_position.x > (ARENA_LEFT + ARENA_RIGHT) / 2.0 else 1.0
	boss.Mount()
	boss.Face(int(-side))
	var sky := Vector2(player.global_position.x + side * 170.0, -45.0)
	var rise := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.tween_property(boss, "global_position", sky, 1.6)
	await rise.finished
	await _say([_line(RIDER, "¿Ves la punta de mi lanza? Es de plomo, un metal blando que casi no sirve como arma. Lo único en este valle que puede matarte es tu propio fuego. Yo solo tengo que usarlo contra ti.")])

	boss.PlayWindup()
	var dive := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	dive.tween_property(boss, "global_position", player.global_position + Vector2(side * 30.0, 20.0), 0.55)
	await dive.finished
	boss.PlayStrike()
	$Impacto.play()
	EventBus.CameraShakeRequested.emit(16.0)
	player.SealFire()
	var health = player.get_node("HealthComponent")
	health.TakeDamage(health.CurrentHealth - 1)
	create_tween().tween_property(player, "modulate", Color(0.5, 0.53, 0.62), 0.8)

	var away := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	away.tween_property(boss, "global_position", Vector2(player.global_position.x + side * 120.0, 20.0), 0.9)
	await away.finished
	await _wait(0.5)
	await _say([
		_line(LION, "Termina de una vez."),
		_line(RIDER, "No. Nadie le canta a un cadáver."),
		_line(RIDER, "Diré que ardiste sola. Que eras tan monstruosa que hasta tu fuego te abandonó. Es una historia mejor. Y al final, bestia, lo único que queda son las historias."),
	])
	ended = true
	DialogueManager.FadeScreen(1.0, 1.8)
	await _wait(2.2)
	_remember("boss_done", true)
	GameState.EnterRegion("egeo")
	get_tree().change_scene_to_file(NEXT_SCENE)

func _update_objective() -> void:
	var message: String
	var prompt := false
	if cutscene:
		message = ""
	elif near_bush():
		message = "Quema la zarza para abrir el camino"
	elif near_jet() and not GameState.GazeUnlocked:
		message = "El géiser cierra el paso. Todavía no puedes cruzarlo"
	elif returned:
		if player.global_position.x > $Pasos/AEspana.global_position.x - 260.0 and not $Pasos/AEspana.existe():
			message = "Asturias · Canto II, próximamente"
		elif near_jet():
			message = "Usa la Mirada para cruzar el géiser"
		else:
			message = "Cruza el valle hacia el este, rumbo a Asturias"
	elif boss_started:
		message = "Derrota al Jinete"
	elif nayade_done:
		message = "Sigue el camino hacia el grito"
	elif restored:
		prompt = near_nayade()
		message = "Hablar con la náyade" if prompt else "Sigue el humo hacia el este"
	elif near_monument() and remaining.is_empty():
		message = "Tocar la piedra tibia"
		prompt = true
	elif not guiding:
		prompt = near_guide()
		message = "Hablar con el fantasma" if prompt else "Busca al fantasma"
	elif not remaining.is_empty():
		message = "Sigue al fantasma y reúne las piezas del monumento"
	else:
		message = "Sigue al fantasma hasta el monumento"
	if message != last_message:
		last_message = message
		hud.set_objective(message, prompt)

func end_run() -> void:
	if ended:
		return
	ended = true
	hud.show_death()
	get_tree().paused = true
