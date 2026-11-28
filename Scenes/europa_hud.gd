extends CanvasLayer

@onready var death: ColorRect = $Death
@onready var retry_button: TextureButton = $Death/Center/Stack/Restart
var restarting := false

func _ready() -> void:
	retry_button.pressed.connect(_restart)
	for icon in get_tree().get_nodes_in_group("control_icons"):
		icon.texture = icon.texture.duplicate()

func update_health(value: int, limit: int, is_boss: bool) -> void:
	var row := $Top/Jefe if is_boss else $Top/Quimera
	row.get_node("Bar").set_health(value, limit)
	row.get_node("Count").text = "%d/%d" % [value, limit]

func update_coins(value: int, total: int) -> void:
	$Top/Coins/Count.text = "%d/%d" % [value, total]

func set_objective(message: String, interact: bool) -> void:
	$Objective/Hint.text = message
	$Objective/Key.visible = interact

func show_death() -> void:
	death.show()
	retry_button.grab_focus()

func _input(event: InputEvent) -> void:
	if death.visible:
		if event.is_action_pressed("restart_level"):
			_restart()
		return
	if event.is_action_pressed("toggle_help"):
		$Controls.visible = not $Controls.visible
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
