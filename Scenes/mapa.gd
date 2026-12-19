extends CanvasLayer
## Mapa del mundo (tecla M). Es un autoload: funciona en cualquier escena.
## Todo el juego es un solo mapa; cada eco abre la región siguiente.

## Cada país es una etapa del recorrido del guion, en orden. "zona": una de las cinco
## regiones del guion. "eco": el que hace falta para llegar. "desde" y "hasta": extremos
## de su escena en píxeles; las etapas sin escena todavía no los llevan.
const REGIONES: Array[Dictionary] = [
	{"id": "egeo", "nombre": "Gruta de la Gorgona", "zona": "Europa", "eco": "", "desde": -32.0, "hasta": 10728.0},
	{"id": "licia", "nombre": "Valle de Licia", "zona": "Europa", "eco": "", "desde": -3960.0, "hasta": 15600.0},
	{"id": "espana", "nombre": "Asturias", "zona": "Europa", "eco": "mirada"},
	{"id": "britania", "nombre": "Inglaterra y Escocia", "zona": "Europa", "eco": "mirada"},
	{"id": "irlanda", "nombre": "Irlanda", "zona": "Europa", "eco": "mirada"},
	{"id": "egipto", "nombre": "Egipto", "zona": "Asia occidental", "eco": "mirada"},
	{"id": "mashu", "nombre": "Monte Mashu", "zona": "Asia occidental", "eco": "mirada"},
	{"id": "rusia", "nombre": "Rusia", "zona": "Asia occidental", "eco": "veneno"},
	{"id": "corea", "nombre": "Corea", "zona": "Asia oriental", "eco": "veneno"},
	{"id": "japon", "nombre": "Japón", "zona": "Asia oriental", "eco": "veneno"},
	{"id": "australia", "nombre": "Australia", "zona": "Oceanía", "eco": "vida"},
	{"id": "nueva_zelanda", "nombre": "Nueva Zelanda", "zona": "Oceanía", "eco": "vida"},
	{"id": "mexico", "nombre": "México", "zona": "América", "eco": "nube"},
	{"id": "puerto_rico", "nombre": "Puerto Rico", "zona": "América", "eco": "nube"},
	{"id": "estados_unidos", "nombre": "Estados Unidos", "zona": "América", "eco": "nube"},
	{"id": "canada", "nombre": "Canadá", "zona": "América", "eco": "nube"},
]
const CASILLA := 640.0 # una pantalla
const ORO := Color(1.0, 0.84, 0.4)
const AZUL := Color(0.16, 0.3, 0.62)
const APAGADO := Color(0.45, 0.45, 0.52)

@onready var lienzo: Control = $Lienzo

func _ready() -> void:
	hide()
	lienzo.draw.connect(_dibujar)

func abierta(region: Dictionary) -> bool:
	return GameState.HasEcho(region.eco)

func _region(id: String) -> Dictionary:
	for region in REGIONES:
		if region.id == id:
			return region
	return {}

func _casilla(region: Dictionary, x: float) -> int:
	return int((clampf(x, region.desde, region.hasta - 1.0) - region.desde) / CASILLA)

func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var region := _region(GameState.Region)
	if player == null or not region.has("desde"):
		return
	GameState.Visited(region.id)[_casilla(region, player.global_position.x)] = true

## Cada región apunta aquí sus fogatas y sus géiseres al cargarse.
func apuntar(fogatas: Node, chorros: Node) -> void:
	var marks: Dictionary = GameState.Marks(GameState.Region)
	marks["fogatas"] = fogatas.get_children().map(func(n: Node2D) -> float: return n.global_position.x)
	marks["chorros"] = chorros.get_children().map(func(n: Node2D) -> float: return n.global_position.x)

func _se_puede_abrir() -> bool:
	var hud := get_tree().get_first_node_in_group("hud")
	return hud != null and hud.visible and not hud.death.visible and not get_tree().paused \
		and not DialogueManager.BlocksInput and not MenuPausa.is_open()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		if visible:
			cerrar()
		elif _se_puede_abrir():
			get_tree().paused = true
			show()
			lienzo.queue_redraw()
	elif visible and event.is_action_pressed("pause"):
		cerrar()
		get_viewport().set_input_as_handled()

func cerrar() -> void:
	hide()
	get_tree().paused = false

# ───────── Dibujo ─────────

func _texto(donde: Vector2, texto: String, color: Color, ancho: float, tam := 16) -> void:
	var font := lienzo.get_theme_default_font()
	lienzo.draw_string_outline(font, donde, texto, HORIZONTAL_ALIGNMENT_CENTER, ancho, tam, 4, Color.BLACK)
	lienzo.draw_string(font, donde, texto, HORIZONTAL_ALIGNMENT_CENTER, ancho, tam, color)

func _dibujar() -> void:
	var ancho := lienzo.size.x
	var arriba := lienzo.size.y / 2.0 - 180.0
	_texto(Vector2(0, arriba + 34), "Mapa", Color(1, 0.96, 0.86), ancho, 32)
	_dibujar_recorrido(ancho, arriba + 96.0)
	_dibujar_regiones(ancho, arriba + 218.0)

## Las regiones recorribles, casilla a casilla: solo se ve lo ya pisado.
func _dibujar_recorrido(ancho: float, y: float) -> void:
	var total := 0.0
	for region in REGIONES:
		if region.has("desde"):
			total += region.hasta - region.desde
	var escala := (ancho - 60.0) / total
	var x := 30.0
	var alto := 34.0
	for region in REGIONES:
		if not region.has("desde"):
			continue
		var largo: float = (region.hasta - region.desde) * escala
		var visto: Dictionary = GameState.Visited(region.id)
		lienzo.draw_rect(Rect2(x, y, largo, alto), Color(0.1, 0.11, 0.17))
		var casillas := ceili((region.hasta - region.desde) / CASILLA)
		for i in casillas:
			if not visto.has(i):
				continue
			var a := x + i * CASILLA * escala
			var b := minf(a + CASILLA * escala, x + largo)
			lienzo.draw_rect(Rect2(a, y, b - a, alto), AZUL)
			lienzo.draw_rect(Rect2(a, y, b - a, alto), Color(0.75, 0.83, 1.0, 0.55), false, 1.0)
		var marks: Dictionary = GameState.Marks(region.id)
		for mark: float in marks.get("chorros", []):
			if visto.has(_casilla(region, mark)):
				lienzo.draw_rect(Rect2(x + (mark - region.desde) * escala - 2, y, 4, alto), Color(0.55, 0.9, 1.0))
		for mark: float in marks.get("fogatas", []):
			if visto.has(_casilla(region, mark)):
				lienzo.draw_rect(Rect2(x + (mark - region.desde) * escala - 2, y + alto - 7, 4, 5), Color(1.0, 0.6, 0.2))
		if GameState.Region == region.id:
			var player := get_tree().get_first_node_in_group("player") as Node2D
			if player != null:
				var px: float = x + (clampf(player.global_position.x, region.desde, region.hasta) - region.desde) * escala
				lienzo.draw_colored_polygon(PackedVector2Array([Vector2(px - 6, y - 12), Vector2(px + 6, y - 12), Vector2(px, y - 3)]), ORO)
		var conocida := not visto.is_empty()
		_texto(Vector2(x, y + alto + 18), region.nombre if conocida else "???", Color.WHITE if conocida else APAGADO, largo)
		x += largo
	# Leyenda
	var leyenda := y + alto + 38.0
	var medio := ancho / 2.0
	lienzo.draw_rect(Rect2(medio - 92, leyenda - 8, 5, 6), Color(1.0, 0.6, 0.2))
	_texto(Vector2(medio - 82, leyenda), "Fogata", Color(0.8, 0.8, 0.85), 50)
	lienzo.draw_rect(Rect2(medio + 14, leyenda - 12, 4, 13), Color(0.55, 0.9, 1.0))
	_texto(Vector2(medio + 24, leyenda), "Géiser", Color(0.8, 0.8, 0.85), 50)

## Las cinco regiones del guion: cada una se abre con el eco de su primera etapa.
func _dibujar_regiones(ancho: float, y: float) -> void:
	var lejanas: Array[Dictionary] = []
	var vistas: Array[String] = []
	for region in REGIONES:
		if region.eco != "" and not vistas.has(region.zona):
			vistas.append(region.zona)
			lejanas.append(region)
	var paso := (ancho - 60.0) / lejanas.size()
	_texto(Vector2(0, y), "Cada eco abre una región", ORO, ancho)
	for i in lejanas.size():
		var region: Dictionary = lejanas[i]
		var libre := abierta(region)
		var caja := Rect2(30.0 + i * paso + 4.0, y + 12.0, paso - 8.0, 50.0)
		lienzo.draw_rect(caja, Color(0.2, 0.15, 0.1) if libre else Color(0.08, 0.09, 0.14))
		lienzo.draw_rect(caja, ORO if libre else Color(0.28, 0.28, 0.34), false, 2.0)
		_texto(caja.position + Vector2(0, 22), region.zona if libre else "???", Color.WHITE if libre else APAGADO, caja.size.x)
		_texto(caja.position + Vector2(0, 41), "Abierta" if libre else "Falta un eco", ORO if libre else APAGADO, caja.size.x)
