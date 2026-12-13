extends Node2D
## Fondo con parallax, en capas (de lejos a cerca):
##   nebulosa (shader, paleta por etapa) · estrellas lejanas · planeta 3D de la etapa
##   · estrellas medias · estrellas cercanas que titilan · polvo.
## Vive en un CanvasLayer propio; lee la cámara (y la etapa, si es el Juego) del padre.

const PALETAS := [   ## base, nube A, nube B (cada una va con su planeta_<n>.png)
	["070814", "3a1d6e", "1f5fa0"],
	["0b0710", "6a2a1a", "c07038"],
	["050c16", "123f66", "5ac0f0"],
	["0d0506", "581010", "e0482a"],
	["040f10", "0f4846", "5ae0c0"],
	["0d0512", "561a48", "e060a0"],
]
const PLANETAS := 6

var _capas := []   ## [{tex, factor, escala, color, titila}]
var _t := 0.0
var _nebulosa: ColorRect
var _mat: ShaderMaterial
var _etapa := -1
var _mezcla := 1.0          ## 0..1 transición de paleta/planeta al cambiar de etapa
var _de: Array = []         ## paleta de partida de la transición
var _planeta_ant := -1
var _polvo: Array = []      ## motas de polvo [pos, vel, tam, alfa] en coordenadas de pantalla

func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/nebulosa.gdshader")
	if OS.has_feature("web") or OS.has_feature("mobile"):
		_mat.set_shader_parameter("octavas", 4)
	_nebulosa = ColorRect.new()
	_nebulosa.material = _mat
	_nebulosa.show_behind_parent = true
	_nebulosa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nebulosa)
	_capas = [
		{"tex": Generador.estrellas(256, 160, 3, false), "factor": 0.08, "escala": 1.0, "color": Color(0.8, 0.85, 1, 0.55), "titila": false},
		{"tex": Generador.estrellas(256, 70, 5, true), "factor": 0.22, "escala": 1.0, "color": Color(1, 1, 1, 0.8), "titila": false, "delante": true},
		{"tex": Generador.estrellas(320, 22, 9, true), "factor": 0.45, "escala": 2.0, "color": Color(1, 1, 1, 1), "titila": true, "delante": true},
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		_polvo.append([Vector2(rng.randf() * 640.0, rng.randf() * 360.0), rng.randf_range(0.55, 0.9), rng.randf_range(0.6, 1.6), rng.randf_range(0.08, 0.22)])
	_aplicar_paleta(_paleta(0))

func _paleta(e: int) -> Array:
	return PALETAS[e % PALETAS.size()].map(func(h): return Color(h))

func _aplicar_paleta(p: Array) -> void:
	_mat.set_shader_parameter("base", p[0])
	_mat.set_shader_parameter("neb_a", p[1])
	_mat.set_shader_parameter("neb_b", p[2])

func _juego():
	var j = get_parent().get_parent()
	return j if j and j.has_method("etapa") else null

func _process(delta: float) -> void:
	_t += delta
	var j = _juego()
	var e: int = j.etapa() if j else 0
	if e != _etapa:
		if _etapa >= 0:
			_de = [_mat.get_shader_parameter("base"), _mat.get_shader_parameter("neb_a"), _mat.get_shader_parameter("neb_b")]
			_planeta_ant = _etapa % PLANETAS
			_mezcla = 0.0
		_etapa = e
	if _mezcla < 1.0:
		_mezcla = minf(1.0, _mezcla + delta / 3.0)
		var a := _paleta(_etapa)
		_aplicar_paleta([_de[0].lerp(a[0], _mezcla), _de[1].lerp(a[1], _mezcla), _de[2].lerp(a[2], _mezcla)])
	var tam := get_viewport_rect().size
	_nebulosa.size = tam
	_mat.set_shader_parameter("tam", tam)
	_mat.set_shader_parameter("cam", _camara() * 0.04)
	_mat.set_shader_parameter("t", _t)
	queue_redraw()

func _camara() -> Vector2:
	var j = get_parent().get_parent()
	if j and j.get("camara"):
		return j.camara.position
	return Vector2(_t * 6.0, -_t * 10.0)   # menú: deriva lenta

func _draw() -> void:
	var tam := get_viewport_rect().size
	var cam := _camara()
	_estrellas(tam, cam, false)
	# planeta de la etapa (y el anterior desvaneciéndose)
	if _planeta_ant >= 0 and _mezcla < 1.0:
		_planeta(tam, cam, _planeta_ant, 1.0 - _mezcla, -_mezcla * 60.0)
	_planeta(tam, cam, maxi(_etapa, 0) % PLANETAS, _mezcla, (1.0 - _mezcla) * 60.0)
	_estrellas(tam, cam, true)
	# polvo: motas tenues que cruzan más rápido que las estrellas (sensación de avance)
	for m in _polvo:
		var p: Vector2 = m[0] - cam * m[1] + Vector2(0, _t * 14.0 * m[1])
		p = Vector2(fposmod(p.x, tam.x + 40.0) - 20.0, fposmod(p.y, tam.y + 40.0) - 20.0)
		draw_circle(p, m[2], Color(0.75, 0.85, 1.0, m[3]))

func _estrellas(tam: Vector2, cam: Vector2, delante: bool) -> void:
	for c in _capas:
		if c.get("delante", false) != delante:
			continue
		var tex: Texture2D = c.tex
		var s: float = c.escala
		var lado := tex.get_size() * s
		var off := Vector2(fposmod(-cam.x * c.factor, lado.x), fposmod(-cam.y * c.factor + _t * 4.0 * c.factor, lado.y)) - lado
		var col: Color = c.color
		if c.titila:
			col.a *= 0.75 + 0.25 * sin(_t * 2.3)
		var y := off.y
		while y < tam.y:
			var x := off.x
			while x < tam.x:
				draw_texture_rect(tex, Rect2(Vector2(x, y), lado), false, col)
				x += lado.x
			y += lado.y

func _planeta(tam: Vector2, cam: Vector2, i: int, alfa: float, desliza: float) -> void:
	var ruta := "res://art/entorno/planeta_%d.png" % i
	if alfa <= 0.01 or not ResourceLoader.exists(ruta):
		return
	var tex := Datos.tex(ruta)
	var lado := tam.y * 0.62
	# esquina superior derecha, con parallax muy lento (está lejísimos)
	var centro := Vector2(tam.x * 0.8, tam.y * 0.26) - cam * 0.015 + Vector2(desliza, 0)
	centro = Vector2(fposmod(centro.x + lado, tam.x + lado * 2.0) - lado, fposmod(centro.y + lado, tam.y + lado * 2.0) - lado)
	draw_texture_rect(tex, Rect2(centro - Vector2(lado, lado) * 0.5, Vector2(lado, lado)), false, Color(0.62, 0.62, 0.7, alfa * 0.85))
