extends Node2D
## Canto II — La gruta de la Gorgona.

const FLOOR_Y := 64.0
const TILE := 32.0
const MEDUSA_HEIGHT := 30.0
const PIT_HALF := 112.0
const CAVE_X := 928.0
const TEACH_X := 1230.0
const MEDUSA_TEACH_X := 1370.0
const CHASE_X := 5808.0
const CAVE_END_X := 9728.0
const FAREWELL_X := 9808.0
const MEDUSA_LAST_X := 9888.0
const WATER_X := 10308.0
# Agua que sube en el último tramo de la huida
const FLOOD_X := 7848.0
const WATER_LOW := 80.0
const WATER_HIGH := 38.0
const WADE_DEPTH := 12.0 # a partir de aquí cuesta avanzar
const WADE_SPEED := 0.75
const MEMORY_TITLE := "«Medusa · la gruta, años antes»"

const MEDUSA := "Medusa"
const LION := "Kímaira (LEÓN)"
const GOAT := "Kímaira (CABRA)"
const DRAGON := "Kímaira (DRAGÓN)"

const VERSES: Array[String] = [
	"Canta, musa, a la que despertó cubierta de sal y sin fuego,",
	"medio enterrada en una orilla que no tenía su nombre;",
	"y canta a la que la encontró: la de los ojos vendados,",
	"la que sabía lo que cuesta ser mirada,",
	"y la escondió en la piedra, como se esconde una brasa bajo la ceniza,",
	"para que dure la noche.",
]

## El orden importa: cada paso presupone los anteriores.
enum Step { SHORE, TO_CAVE, LEARN, CROSSED, CHASE, FAREWELL, WHEEL, DONE }

@onready var player: CharacterBody2D = $Player
@onready var medusa: AnimatedSprite2D = $Medusa
@onready var hunters = $Enfrenadores
@onready var cart = $Carro
@onready var camera = $GameCamera
@onready var music: AudioStreamPlayer = $Musica
@onready var hud = $HUD
var health: Node
var step: int = Step.SHORE
var cutscene := false
var ended := false
var last_message := ""
var safe_position := Vector2.ZERO
var pits: Array[Vector2] = []
var medusa_goal := 0.0
var run_speed := 0.0
var flooding := false

func _ready() -> void:
	GameState.EnterRegion("egeo")
	Mapa.apuntar($Fogatas, $Chorros)
	player.SealFire() # también si se abre esta escena directamente
	health = player.get_node("HealthComponent")
	run_speed = player.Speed
	health.Died.connect(end_run)
	hud.player_health = health
	hud.hide_pieces()
	hud.set_objective("", false)
	for jet in $Chorros.get_children():
		pits.append(Vector2(jet.global_position.x - PIT_HALF, jet.global_position.x + PIT_HALF))
	pits.sort() # de oeste a este
	hunters.pits = pits
	hunters.ground = ground_y
	cart.petrified.connect(_on_cart_petrified)
	_loop($Olas.stream)
	$Olas.play()
	_play_music("gruta")

	step = GameState.Progress.get("canto2", Step.SHORE)
	if GameState.HasCheckpoint:
		player.global_position = GameState.CheckpointPosition
		camera.global_position.x = player.global_position.x
	safe_position = player.global_position
	_update_view()
	if step == Step.SHORE:
		_play_intro()
		return

	if step == Step.DONE:
		_open_return()
		DialogueManager.FadeScreen(0.0, 1.0)
		return

	medusa.global_position.x = player.global_position.x + 70.0
	medusa_goal = medusa.global_position.x
	medusa.global_position.y = ground_y(medusa_goal) - MEDUSA_HEIGHT
	DialogueManager.FadeScreen(0.0, 1.0)
	if step >= Step.FAREWELL:
		_dismiss_guards()
	if step == Step.CHASE:
		_begin_chase()
	elif step == Step.WHEEL:
		_bridle_medusa()
		medusa.hide() # ya va dentro del carro
		_begin_cart()

## Ya pasó todo: la gruta queda vacía y se puede recorrer y volver al valle.
func _open_return() -> void:
	medusa.hide()
	hunters.stop()
	_dismiss_guards()
	for crossbow in $Ballestas.get_children():
		crossbow.queue_free()
	$Muros/Agua/Forma.set_deferred("disabled", true)
	$AlValle.abierto = true

func _advance(next: int) -> void:
	step = next
	GameState.Progress["canto2"] = next

func _loop(stream: AudioStreamWAV) -> void:
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)

func _play_music(track: String) -> void:
	music.stream = load("res://Assets/Audio/%s.wav" % track)
	_loop(music.stream)
	music.play()

func _line(speaker: String, text: String, memory_title := "") -> Dictionary:
	return {"speaker": speaker, "text": text, "is_memory": memory_title != "", "memory_title": memory_title}

func _say(lines: Array) -> void:
	DialogueManager.PlayLines(lines)
	await DialogueManager.DialogueFinished

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

## Siguiente paso de física. Si la escena se reinició entretanto, el guion viejo no sigue.
func _frame() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		await tree_entered

func _physics_process(delta: float) -> void:
	if ended:
		return
	_update_view()
	_move_medusa(delta)
	_check_pit()
	_update_flood(delta)
	if not cutscene:
		var x := player.global_position.x
		if step == Step.LEARN and x > pits[0].x - 70.0 and player.is_on_floor():
			hud.teach("Mirada", true, true) # el mundo se detiene hasta que la usa
		match step:
			Step.TO_CAVE when x > TEACH_X: _play_lesson()
			Step.LEARN when x > pits[0].y + 45.0: _play_crossed()
			Step.CROSSED when x > CHASE_X: _play_torches()
			Step.CHASE when x > FAREWELL_X: _play_farewell()
			Step.FAREWELL when x > WATER_X: _play_sacrifice()
	_update_objective()

# ───────── Ambiente, Medusa y fosos ─────────

func _update_view() -> void:
	var x := player.global_position.x
	var dawn := Color(1.0, 0.88, 0.86)
	var cave := Color(0.5, 0.54, 0.68)
	var night := Color(0.36, 0.38, 0.58)
	var inside := cave if step < Step.CHASE else night
	var inside_weight := smoothstep(CAVE_X - 150.0, CAVE_X + 250.0, x)
	$Atmosfera.color = dawn.lerp(inside, inside_weight)
	var outside := smoothstep(CAVE_END_X - 300.0, CAVE_END_X, x)
	$Player/Brillo.energy = 0.55 * inside_weight * (1.0 - outside)
	# Al otro lado de la gruta ya es de noche
	var sky := Color(0.35, 0.5, 0.95) if x > CHASE_X else Color.WHITE
	$Fondo/Cielo.modulate = sky
	$Fondo/Montes.modulate = sky.darkened(0.25) if x > CHASE_X else Color.WHITE
	$Fondo/NubesAltas.modulate = sky
	$Fondo/NubesDensas.modulate = sky
	$Fondo/NubesBajas.modulate = sky
	for water: ColorRect in [$AguaGruta, $AguaFinal, $Fondo/Mar, $Fondo/MarNoche]:
		water.material.set_shader_parameter("ambiente", $Atmosfera.color)
	$Olas.volume_db = lerpf(-14.0, -34.0, inside_weight * (1.0 - outside))

## Altura del suelo en x. Sobre un foso, la del terreno llano.
func ground_y(x: float) -> float:
	var column := floori(x / TILE)
	if $Suelo.get_cell_source_id(Vector2i(column, 3)) == -1:
		return FLOOR_Y
	var row := 3 # se sube desde abajo: las plataformas elevadas no cuentan
	while $Suelo.get_cell_source_id(Vector2i(column, row - 1)) != -1:
		row -= 1
	return row * TILE

func _ground_medusa(delta: float) -> void:
	var y := ground_y(medusa.global_position.x) - MEDUSA_HEIGHT
	medusa.global_position.y = move_toward(medusa.global_position.y, y, 260.0 * delta)

func _move_medusa(delta: float) -> void:
	if cutscene: # en las cinemáticas la mueve el guion
		return
	match step:
		Step.TO_CAVE: medusa_goal = MEDUSA_TEACH_X
		Step.LEARN, Step.CROSSED, Step.CHASE:
			medusa_goal = minf(_beyond_pits(player.global_position.x + 95.0), MEDUSA_LAST_X)
			if step == Step.CROSSED:
				medusa_goal = minf(medusa_goal, CHASE_X + 60.0)
		_: return
	var x := medusa.global_position.x
	var next := move_toward(x, medusa_goal, (270.0 if step >= Step.LEARN else 130.0) * delta)
	_pose_medusa(next - x)
	medusa.global_position.x = next
	_ground_medusa(delta)

## Espera al borde del foso y cruza cuando Kímaira ya va sobre el puente.
func _beyond_pits(goal: float) -> float:
	for pit in pits:
		if goal > pit.x - 25.0 and player.global_position.x < pit.x - 10.0:
			return minf(goal, pit.x - 25.0)
		if player.global_position.x >= pit.x - 10.0 and goal < pit.y + 30.0 and goal > pit.x:
			return pit.y + 30.0
	return goal

func _pose_medusa(movement: float) -> void:
	if absf(movement) > 0.01:
		medusa.play("walk")
		medusa.flip_h = movement < 0.0
	else:
		medusa.play("idle")
		medusa.flip_h = player.global_position.x < medusa.global_position.x

func _walk_medusa_to(x: float, speed: float) -> void:
	while absf(medusa.global_position.x - x) > 1.0:
		await _frame()
		if get_tree().paused: # menú de pausa
			continue
		var before := medusa.global_position.x
		medusa.global_position.x = move_toward(before, x, speed / 60.0)
		_pose_medusa(medusa.global_position.x - before)
		_ground_medusa(1.0 / 60.0)
	medusa.play("idle")
	medusa.flip_h = player.global_position.x < x

## Sube mientras dura la huida y se retira al salir de la gruta. El reflejo la sigue solo.
func _update_flood(delta: float) -> void:
	if step == Step.CHASE and not flooding and player.global_position.x > FLOOD_X:
		flooding = true
		EventBus.CameraShakeRequested.emit(5.0)
	var rising := flooding and step == Step.CHASE
	var water: ColorRect = $AguaGruta
	water.offset_top = move_toward(water.offset_top, WATER_HIGH if rising else WATER_LOW, (5.0 if rising else 22.0) * delta)
	var feet := player.global_position.y + 32.0
	var wading: bool = step == Step.CHASE and feet - water.offset_top > WADE_DEPTH
	player.Speed = run_speed * (WADE_SPEED if wading else 1.0)

func _check_pit() -> void:
	var position_now := player.global_position
	if position_now.y > 210.0:
		player.global_position = safe_position
		player.velocity = Vector2.ZERO
		health.TakeDamage(15)
		return
	if not player.is_on_floor():
		return
	for pit in pits:
		if position_now.x > pit.x - 60.0 and position_now.x < pit.y + 60.0:
			return
	safe_position = position_now

# ───────── 2.1 La orilla ─────────

func _play_intro() -> void:
	cutscene = true
	player.ControlsLocked = true
	player.modulate = Color(0.55, 0.6, 0.7)
	DialogueManager.FadeScreen(1.0, 0.0)
	await _wait(1.0)
	var lines: Array = []
	for verse in VERSES:
		lines.append(_line("Musa", verse))
	await _say(lines)
	DialogueManager.FadeScreen(0.0, 2.0)
	await _wait(2.2)
	await _walk_medusa_to(230.0, 90.0)
	await _wait(0.3)
	await _say([
		_line(MEDUSA, "Tienes tres cabezas y ninguna sabe callarse. Te oí desde el otro lado del agua."),
		_line(GOAT, "¿Vas a comerme?"),
		_line(MEDUSA, "Si quisiera comerte, no me habría vendado los ojos. Levántate. O arrástrate, me da igual, pero ve hacia allá."),
	])
	create_tween().tween_property(player, "modulate", Color.WHITE, 1.0)
	player.ControlsLocked = false
	hud.show_title("Canto II", "La gruta de la Gorgona")
	_advance(Step.TO_CAVE)
	GameState.SetCheckpoint(player.global_position)
	cutscene = false

# ───────── 2.2 El primer Eco ─────────

func _play_lesson() -> void:
	cutscene = true
	player.ControlsLocked = true
	await _walk_medusa_to(MEDUSA_TEACH_X, 130.0)
	await _say([
		_line(MEDUSA, "Escúchame bien, porque no lo voy a repetir. Cuando una criatura te entrega su poder, no te lo presta: te lo regala. A eso lo llamamos eco. Se queda contigo aunque ella muera."),
		_line(DRAGON, "¿Y qué me vas a dar tú? ¿Tu cara?"),
		_line(MEDUSA, "Mi mirada. Es peor."),
	])
	await _drop_blindfold()
	await _play_memory()
	$Eco.play()
	_flash(0.6, 0.8)
	player.UnlockGaze()
	await _wait(0.8)
	await _say([
		_line(MEDUSA, "El plomo te quitó el fuego, pero ahora llevas mi mirada. Gira la rueda del ratón para ver tus ataques y equiparte el que quieras."),
		_line(MEDUSA, "Por ahora solo tienes uno. Ya habrá más. Lo usas con el clic derecho."),
	])
	player.ControlsLocked = false
	hud.teach("Rueda", true, true, true) # espera a que gire la rueda
	_advance(Step.LEARN)
	GameState.SetCheckpoint(player.global_position)
	cutscene = false

## Medusa se descubre los ojos y la venda cae al agua de la gruta.
func _drop_blindfold() -> void:
	var cloth: Sprite2D = $Venda
	medusa.play("sin_venda")
	cloth.global_position = medusa.global_position + Vector2(0, -14)
	cloth.modulate = Color.WHITE
	cloth.show()
	var surface: float = $AguaGruta.offset_top
	var fall := create_tween()
	fall.tween_property(cloth, "global_position:y", surface, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(cloth, "global_position:x", cloth.global_position.x - 26.0, 1.5)
	fall.parallel().tween_property(cloth, "rotation", 0.5, 0.75)
	fall.tween_property(cloth, "global_position:y", surface + 46.0, 1.6)
	fall.parallel().tween_property(cloth, "rotation", -0.4, 1.6)
	fall.parallel().tween_property(cloth, "modulate", Color(0.3, 0.5, 0.6, 0.0), 1.6)
	await fall.finished
	cloth.hide()

## 2.2a — La venda de Medusa
func _play_memory() -> void:
	DialogueManager.FadeScreen(1.0, 0.4)
	await _wait(0.5)
	var stage := $Recuerdo
	var past: AnimatedSprite2D = $Recuerdo/Medusa
	var girl: AnimatedSprite2D = $Recuerdo/Nina
	player.hide()
	medusa.hide()
	stage.show()
	past.play("sin_venda")
	girl.play("walk")
	DialogueManager.SetMemoryFilter(true)
	DialogueManager.FadeScreen(0.0, 0.5)

	# La niña avanza por las piedras, resbala; Medusa se tapa los ojos con la manga
	var scene := stage.create_tween()
	scene.tween_property(girl, "position:x", -30.0, 1.3)
	scene.tween_property(girl, "rotation", 0.9, 0.18)
	scene.parallel().tween_property(girl, "position", Vector2(-14, -18), 0.18)
	scene.tween_callback(func() -> void:
		girl.play("resbalar")
		past.play("cubrirse"))
	scene.tween_interval(0.7)
	scene.tween_property(girl, "rotation", 0.0, 0.35)
	scene.parallel().tween_property(girl, "position", Vector2(6, -32), 0.35)
	scene.tween_callback(girl.play.bind("idle"))
	await scene.finished
	await _say([_line("Niña", "No abras los ojos. Yo te digo dónde pisar.", MEMORY_TITLE)])

	DialogueManager.SetMemoryFilter(true)
	DialogueManager.FadeScreen(1.0, 0.4)
	await _wait(0.5)
	DialogueManager.SetMemoryFilter(false)
	stage.hide()
	player.show()
	medusa.show()
	medusa.play("idle")
	DialogueManager.FadeScreen(0.0, 0.5)
	await _wait(0.5)

func _play_crossed() -> void:
	cutscene = true
	player.ControlsLocked = true
	await _walk_medusa_to(player.global_position.x + 75.0, 270.0)
	await _say([
		_line(GOAT, "Recuerdo la mano de esa niña. Pero yo nunca había estado aquí."),
		_line(MEDUSA, "Es un recuerdo mío. Ahora ya sabes por qué llevo la venda."),
		_line(LION, "No me sirve. Yo quiero mi fuego."),
		_line(MEDUSA, "Tu fuego está atrapado bajo un tapón de plomo y no va a volver hasta que sepas para qué lo quieres. Mientras tanto, aprende esto: estar quieto no es lo mismo que estar muerto. Congelar a alguien te da tiempo. Yo llevo treinta años ganando tiempo así."),
	])
	player.ControlsLocked = false
	_advance(Step.CROSSED)
	cutscene = false

# ───────── 2.3 La brida ─────────

## Las antorchas aparecen por detrás: la Orden ha seguido el rastro.
func _play_torches() -> void:
	cutscene = true
	player.ControlsLocked = true
	_begin_chase(620.0)
	camera.SetTarget(hunters)
	await _wait(1.5)
	camera.SetTarget(player)
	await _wait(0.5)
	player.ControlsLocked = false
	cutscene = false

func _begin_chase(distance := 400.0) -> void:
	_advance(Step.CHASE)
	_play_music("huida")
	EventBus.CameraShakeRequested.emit(5.0)
	hunters.start_chase(player.global_position.x - distance)
	for rock in $Derrumbes.get_children():
		rock.floor_y = ground_y(rock.global_position.x)
		rock.armed = true

## Nadie más interviene en el final: la escena es de Medusa.
func _dismiss_guards() -> void:
	for guard in $Guardias.get_children():
		guard.queue_free()

func _play_farewell() -> void:
	cutscene = true
	player.ControlsLocked = true
	hunters.stop()
	_dismiss_guards()
	music.volume_db = -20.0
	await _walk_medusa_to(MEDUSA_LAST_X, 270.0)
	await _say([
		_line(GOAT, "Vámonos. Puedes venir conmigo."),
		_line(MEDUSA, "Juntas dejamos dos rastros. Si nos separamos, tendrán que elegir uno, y elegirán a la que se quede quieta."),
		_line(LION, "¡No!"),
		_line(MEDUSA, "Niña, llevo treinta años convirtiendo hombres en piedra y no he ganado nada con eso. Si quieres agradecérmelo, vete. Y no dejes que ellos decidan cómo termina tu historia."),
	])
	player.ControlsLocked = false
	_advance(Step.FAREWELL)
	GameState.SetCheckpoint(player.global_position)
	cutscene = false

func _play_sacrifice() -> void:
	cutscene = true
	player.ControlsLocked = true
	$Muros/Agua/Forma.set_deferred("disabled", false)
	player.DisplaySprite.flip_h = true
	camera.SetTarget(medusa)
	await _wait(1.2)
	medusa.flip_h = true
	hunters.start_chase(MEDUSA_LAST_X - 330.0)
	hunters.target = medusa
	while hunters.global_position.x < MEDUSA_LAST_X - 95.0:
		await _frame()

	# Se arranca la venda
	music.stop()
	medusa.play("sin_venda")
	$Petrificar.play()
	_flash(0.95, 1.4)
	EventBus.CameraShakeRequested.emit(10.0)
	hunters.turn_to_stone()
	await _wait(2.4)

	# La brida llega de la oscuridad: solo se oye el hierro
	DialogueManager.FadeScreen(1.0, 0.15)
	await _wait(0.5)
	$Brida.play()
	_bridle_medusa()
	await _wait(1.0)
	DialogueManager.FadeScreen(0.0, 0.6)
	await _wait(1.6)
	await _load_medusa()
	camera.SetTarget(player)
	await _wait(1.2)
	_advance(Step.WHEEL)
	GameState.SetCheckpoint(player.global_position)
	_begin_cart()
	cutscene = false

## Se la llevan en un carro cubierto.
func _load_medusa() -> void:
	cart.global_position = Vector2(MEDUSA_LAST_X - 430.0, FLOOR_Y)
	cart.show()
	var arrive := create_tween()
	arrive.tween_property(cart, "global_position:x", MEDUSA_LAST_X - 78.0, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await arrive.finished
	await _wait(0.5)
	var board := create_tween()
	board.tween_property(medusa, "global_position", medusa.global_position + Vector2(-40, -16), 0.7)
	board.parallel().tween_property(medusa, "modulate:a", 0.0, 0.7)
	await board.finished
	medusa.hide()
	$Brida.play()
	await _wait(0.6)
	var depart := create_tween()
	depart.tween_property(cart, "global_position:x", MEDUSA_LAST_X, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await depart.finished

func _bridle_medusa() -> void:
	medusa.global_position = Vector2(MEDUSA_LAST_X, FLOOR_Y - MEDUSA_HEIGHT)
	medusa.play("embridada")
	medusa.modulate = Color(0.75, 0.75, 0.85)
	medusa.flip_h = true
	if not hunters.stone: # al reaparecer tras morir
		hunters.start_chase(MEDUSA_LAST_X - 90.0)
		hunters.turn_to_stone()
	hunters.get_node("Dano/Forma").set_deferred("disabled", true)

func _begin_cart() -> void:
	$Muros/Agua/Forma.set_deferred("disabled", false)
	player.ControlsLocked = false
	hud.teach("Mirada", true, false, true)
	cart.launch()

## La cabra congela la rueda un instante, se aparta y el carro sigue su camino.
func _on_cart_petrified() -> void:
	cutscene = true
	player.ControlsLocked = true
	_advance(Step.DONE)
	$Petrificar.play()
	EventBus.CameraShakeRequested.emit(6.0)
	await _wait(0.9)
	var sprite: AnimatedSprite2D = player.DisplaySprite
	var aside := create_tween()
	aside.tween_property(sprite, "position:y", -9.0, 0.35)
	aside.parallel().tween_property(player, "modulate", Color(0.72, 0.74, 0.82), 0.35)
	await aside.finished
	await _wait(0.4)
	cart.leave()
	await cart.gone
	sprite.flip_h = false # lo ve alejarse
	var back := create_tween()
	back.tween_property(sprite, "position:y", 0.0, 0.35)
	back.parallel().tween_property(player, "modulate", Color.WHITE, 0.35)
	await _wait(0.8)
	await _say([
		_line(DRAGON, "Quedan cuatro regiones. Cuatro criaturas que todavía están libres."),
		_line(GOAT, "No conocemos a ninguna."),
		_line(LION, "Entonces empecemos por presentarnos."),
		_line(GOAT, "Y luego volvemos por Medusa."),
		_line(LION, "Por eso hago este viaje."),
	])
	DialogueManager.FadeScreen(1.0, 1.8)
	await _wait(2.0)
	$Cierre.show()
	hud.hide()
	_open_return()
	GameState.SetCheckpoint(player.global_position)
	DialogueManager.FadeScreen(0.0, 1.0)

func _unhandled_input(event: InputEvent) -> void:
	if $Cierre.visible and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		$Cierre.hide()
		hud.show()
		player.ControlsLocked = false
		cutscene = false
		# El eco recibido abre la región siguiente del mapa
		await hud.show_title("Nueva región", "Asturias")
		hud.teach("Mapa", false, false, true)

func _flash(strength: float, duration: float) -> void:
	var white: ColorRect = $Destello/Blanco
	white.color.a = strength
	create_tween().tween_property(white, "color:a", 0.0, duration)

func _update_objective() -> void:
	var message := ""
	if not cutscene:
		match step:
			Step.TO_CAVE: message = "Sigue a Medusa hacia la gruta"
			Step.LEARN: message = "Congela el chorro y cruza antes de 3 s"
			Step.CROSSED: message = "Sigue a Medusa"
			Step.CHASE: message = "¡El agua sube! Corre hacia la salida" if flooding else "¡La Orden! Huye y congela lo que te cierre el paso"
			Step.FAREWELL: message = "Huye hacia el agua"
			Step.WHEEL: message = "¡Detén el carro con la Mirada!"
			Step.DONE: message = "Vuelve al valle por el este"
	if message != last_message:
		last_message = message
		hud.set_objective(message, false)

func end_run() -> void:
	if ended:
		return
	ended = true
	hud.show_death()
	get_tree().paused = true
