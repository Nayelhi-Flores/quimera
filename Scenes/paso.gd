extends Area2D
## Paso entre regiones del mapa: al cruzarlo se sigue en la región vecina.
## Si la escena de destino todavía no existe, el paso avisa y no lleva a ninguna parte.

@export var region := ""
@export_file("*.tscn") var escena := ""
@export var destino := Vector2.ZERO ## dónde aparece Kímaira al otro lado
@export var abierto := true
var viajando := false

func _ready() -> void:
	add_to_group("pasos")

func existe() -> bool:
	return ResourceLoader.exists(escena)

func _physics_process(_delta: float) -> void:
	if viajando or not abierto or DialogueManager.IsActive or not existe():
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player"):
			_viajar(body)
			return

func _viajar(player: Node) -> void:
	viajando = true
	player.ControlsLocked = true
	DialogueManager.FadeScreen(1.0, 0.35)
	await get_tree().create_timer(0.4, false).timeout
	GameState.Travel(region, destino)
	get_tree().change_scene_to_file(escena)
