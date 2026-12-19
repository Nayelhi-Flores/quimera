extends VBoxContainer
## Selector de ataques: aparece al girar la rueda del ratón, enseña los
## disponibles con el equipado en grande, y se va solo.

const ICONS := "res://Assets/Sprites/UI/Ataques/%s.png"
const LINGER := 2.0
const BIG := 40.0
const SMALL := 28.0
const GOLD := Color(1.0, 0.84, 0.4)

@onready var row: HBoxContainer = $Fila
@onready var title: Label = $Nombre
var player: Node = null
var shown_for := 0.0

func _ready() -> void:
	modulate.a = 0.0

func follow(who: Node) -> void:
	player = who
	player.connect("AttackWheel", open)

func open() -> void:
	shown_for = LINGER
	for slot in row.get_children():
		slot.free()
	title.text = ""
	for attack: Dictionary in player.GetAttacks():
		row.add_child(_slot(attack))
		if attack.equipped:
			title.text = attack.name + (" · sellado" if attack.sealed else "")

func _slot(attack: Dictionary) -> PanelContainer:
	var slot := PanelContainer.new()
	var side := BIG if attack.equipped else SMALL
	slot.custom_minimum_size = Vector2(side, side)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.12, 0.9)
	style.border_color = GOLD if attack.equipped and not attack.sealed else Color(0.35, 0.33, 0.36)
	style.set_border_width_all(2)
	slot.add_theme_stylebox_override("panel", style)
	var icon := TextureRect.new()
	icon.texture = load(ICONS % attack.id)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if attack.sealed: # el plomo de Belerofonte
		icon.modulate = Color(0.35, 0.37, 0.42)
	slot.add_child(icon)
	return slot

func _process(delta: float) -> void:
	if not get_tree().paused:
		shown_for -= delta
	var wanted: bool = shown_for > 0.0 and not DialogueManager.IsActive and not MenuPausa.is_open() and not Mapa.visible
	modulate.a = move_toward(modulate.a, 1.0 if wanted else 0.0, delta * 6.0)
