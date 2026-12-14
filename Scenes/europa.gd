extends Node2D

const MONUMENT_START_FRAME := 3

@onready var player: CharacterBody2D = $Player
@onready var boss: CharacterBody2D = $Enemy
@onready var guide: Sprite2D = $Fantasma
@onready var monument: Sprite2D = $Monumento
@onready var hud = $HUD
var remaining: Array[Node] = []
var total := 0
var guiding := false
var restored := false
var boss_defeated := false
var ended := false
var elapsed := 0.0
var last_message := ""
var home_position := Vector2.ZERO

func _ready() -> void:
	home_position = guide.global_position
	monument.frame = MONUMENT_START_FRAME

	var health = player.get_node("HealthComponent")
	var boss_health = boss.get_node("HealthComponent")
	health.HealthChanged.connect(hud.update_health.bind(false))
	boss_health.HealthChanged.connect(hud.update_health.bind(true))
	health.Died.connect(end_run)
	boss_health.Died.connect(_on_boss_died)
	hud.update_health(health.MaxHealth, health.MaxHealth, false)
	hud.update_health(boss_health.MaxHealth, boss_health.MaxHealth, true)
	remaining = $Monedas.get_children()
	total = remaining.size()
	for coin in remaining:
		coin.body_entered.connect(_on_coin_entered.bind(coin))
	hud.update_coins(0, total)
	_update_objective()

func _collected() -> int:
	return total - remaining.size()

func _on_coin_entered(body: Node, coin: Area2D) -> void:
	if ended or body != player or not remaining.has(coin):
		return
	remaining.erase(coin)
	coin.hide()
	coin.queue_free()
	hud.update_coins(_collected(), total)
	# 0 monedas = frame 3, 1 = frame 2, 2 = frame 1, 3 = frame 0
	monument.frame = maxi(0, MONUMENT_START_FRAME - _collected())
	_update_objective()

func _on_boss_died() -> void:
	boss_defeated = true
	_update_objective()

func _unhandled_input(event: InputEvent) -> void:
	if ended or not event.is_action_pressed("interact"):
		return

	if near_monument() and remaining.is_empty() and not restored:
		restored = true
		guiding = true
	elif not guiding and player.global_position.distance_to(guide.global_position) < 70:
		guiding = true

	_update_objective()

func near_monument() -> bool:
	return player.global_position.distance_to(monument.global_position) < 65

func _physics_process(delta: float) -> void:
	if ended:
		return
	if player.global_position.y > 420:
		player.get_node("HealthComponent").TakeDamage(player.get_node("HealthComponent").MaxHealth)
		return
	elapsed += delta
	var destination := home_position
	if guiding:
		if not remaining.is_empty():
			destination = remaining[0].global_position + Vector2(0, -24)
		elif not restored or boss_defeated:
			destination = monument.global_position + Vector2(0, -36)
		elif is_instance_valid(boss):
			destination = boss.global_position + Vector2(0, -70)
		# Stay within sight even when the next destination is across the level.
		destination.x = clampf(destination.x, player.global_position.x - 92, player.global_position.x + 92)
	destination.y += sin(elapsed * 3) * 3
	guide.global_position = guide.global_position.move_toward(destination, delta * 220)
	_update_objective()

func _update_objective() -> void:
	var message: String
	var prompt := false
	if restored and boss_defeated:
		message = "Recuerdo recuperado · Jefe derrotado"
	elif near_monument() and not restored and remaining.is_empty():
		message = "Activar el monumento"
		prompt = true
	elif not guiding:
		prompt = player.global_position.distance_to(guide.global_position) < 70
		message = "Hablar con el fantasma" if prompt else "Buscá al fantasma"
	elif not remaining.is_empty():
		message = "Seguí al fantasma y recogé las monedas"
	elif not restored:
		message = "Seguí al fantasma hasta el monumento"
	else:
		message = "Seguí al fantasma hasta el jefe"
	if message != last_message:
		last_message = message
		hud.set_objective(message, prompt)

func end_run() -> void:
	if ended:
		return
	ended = true
	hud.show_death()
	get_tree().paused = true