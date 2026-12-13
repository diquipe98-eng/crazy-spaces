extends "res://tests/prueba.gd"
## Mide la PRESIÓN de una partida larga (bot invencible, 15 min, elige mejoras).
##   godot --headless --path . res://tests/prueba_presion.tscn --fixed-fps 30 [-- --minutos=15]
## Cada 30 s: enemigos vivos (media), bajas/s, enemigos y balas cerca de la nave
## (amenaza real), golpes que habría recibido y la vida media de lo que aparece.

var _ventana := {}
var _minutos := 15.0
var _filas := []
var _prev := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--minutos="):
			_minutos = float(a.split("=")[1])
	seed(4242)
	super()
	print("  seg etapa  vivos  bajas/s  cerca<140  balas<90  golpes  vida_media  dps_est  poder")

func _process(delta: float) -> void:
	if juego == null or juego.N == null:
		return
	_invencible = false
	juego.N.inv = maxf(juego.N.inv, 0.05)
	super(delta)
	var bajas0: int = _prev.get("bajas", juego.bajas)
	var vg0: float = _prev.get("vg", juego.vida_generada)
	var ng0: int = _prev.get("ng", juego.enemigos_generados)
	_prev = {"bajas": juego.bajas, "vg": juego.vida_generada, "ng": juego.enemigos_generados}
	if juego.estado != "jugando" or juego.jefe != null:
		return
	var N = juego.N
	var w := _ventana
	w.cuadros = w.get("cuadros", 0) + 1
	w.vivos = w.get("vivos", 0) + juego.enemigos.size()
	w.bajas = w.get("bajas", 0) + juego.bajas - bajas0
	w.vida = w.get("vida", 0.0) + juego.vida_generada - vg0
	w.gen = w.get("gen", 0) + juego.enemigos_generados - ng0
	var cerca := 0
	for e in juego.enemigos:
		if not e.es_jefe and e.pos.distance_to(N.pos) < 140.0:
			cerca += 1
	var balas := 0
	for b in juego.balas_enemigas:
		if b.pos.distance_to(N.pos) < 90.0:
			balas += 1
	w.cerca = w.get("cerca", 0) + cerca
	w.balas = w.get("balas", 0) + balas
	# "golpe": un enemigo o bala tocando la nave (aunque sea invencible)
	for e in juego.enemigos:
		if e.pos.distance_to(N.pos) < e.radio + 8.0:
			w.golpes = w.get("golpes", 0) + 1
			break
	var seg := 1.0 / 30.0
	w.t = w.get("t", 0.0) + seg
	if w.t >= 30.0:
		var c: float = w.cuadros
		var fila := "%5d %5d %6.1f %8.2f %10.2f %9.2f %7d %11.0f %8.0f %9s" % [juego.tiempo, juego.etapa(), w.vivos / c, w.bajas / w.t, w.cerca / c, w.balas / c, w.get("golpes", 0), w.vida / maxf(1.0, w.gen), N.dps_estimado(), "%.0f" % juego.poder]
		print(fila)
		_filas.append(fila)
		_ventana = {}
	if juego.tiempo >= _minutos * 60.0:
		get_tree().quit()

func _terminar() -> void:
	pass
