extends Node2D

const NEXT_SCENE := "res://Scenes/europa.tscn"
const VERSES: Array[String] = [
	"Canta, musa, la historia de Kímaira, la que nació monstruo,",
	"hija de Tifón y de Equidna, la de tres voces y una sola herida.",
	"Canta el valle que ardió en Licia, y al hombre que se fue sin mirar atrás,",
	"porque le importaba más contar su hazaña que comprobar si su enemiga había muerto.",
	"Canta las cinco regiones y los cinco ecos.",
	"Y canta, sobre todo, el regreso: porque toda bestia, como todo hombre,",
	"solo quiere volver a la tierra donde durmió sin miedo.",
]

@onready var ember_sound: AudioStreamPlayer = $Brasa

func _ready() -> void:
	GameState.NewGame()
	var stream := ember_sound.stream as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	ember_sound.play()
	var title := create_tween()
	title.tween_property($Rotulo/Titulo, "modulate:a", 1.0, 1.0).set_delay(0.4)
	title.tween_property($Rotulo/Titulo, "modulate:a", 0.0, 0.8).set_delay(1.8)
	await title.finished

	var lines: Array = []
	for verse in VERSES:
		lines.append({"speaker": "Musa", "text": verse})
	DialogueManager.PlayLines(lines)
	await DialogueManager.DialogueFinished

	DialogueManager.FadeScreen(1.0, 1.2)
	create_tween().tween_property(ember_sound, "volume_db", -50.0, 1.2)
	await get_tree().create_timer(1.3, false).timeout
	get_tree().change_scene_to_file(NEXT_SCENE)
