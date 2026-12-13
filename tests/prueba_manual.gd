extends Node
## Disparo manual: la nave no dispara sin apretar, dispara hacia donde apuntas
## y el cañón hace +15%. Ejecutar:
##   godot --headless --path . res://tests/prueba_manual.tscn
var fallos := 0

func comprobar(c: bool, m: String) -> void:
	print("  ✓ " if c else "  ✗ ", m)
	if not c:
		fallos += 1

func _ready() -> void:
	Progreso.guardado_activo = false
	Progreso.saltar_tutorial()
	var previo := Ajustes.modo_disparo
	var juego = load("res://scenes/juego.tscn").instantiate()
	add_child(juego)
	juego.set_process(false)
	await get_tree().process_frame
	Ajustes.modo_disparo = "manual"
	juego.nueva_partida()
	juego.estado = "jugando"
	juego.prox_jefe = 1e9
	juego._t_oleada = 1e9
	# un blanco a la derecha
	juego._generar_enemigo("tank", false)
	var e = juego.enemigos[-1]
	e.pos = Vector2(150, 0); e.vida = 1e9; e.vida_max = 1e9; e.rapidez = 0.0; e.disparo = 1e9; e.contacto = 1e9
	var N = juego.N
	# sin apretar: no dispara
	for i in 30:
		N.manual_dir = Vector2.LEFT; N.manual_fuego = false
		N._armas(1.0 / 30.0)
	comprobar(juego.balas.filter(func(b): return b.tipo == "laser").is_empty(), "sin apretar no sale ningún láser")
	# apretando hacia la izquierda (el blanco está a la derecha)
	for i in 30:
		N.manual_dir = Vector2.LEFT; N.manual_fuego = true
		N._armas(1.0 / 30.0)
	var lasers: Array = juego.balas.filter(func(b): return b.tipo == "laser")
	comprobar(lasers.size() > 0, "apretando dispara (%d láseres)" % lasers.size())
	comprobar(lasers.all(func(b): return b.vel.x < 0.0), "los láseres van hacia donde apuntas, no al enemigo")
	var dano_manual: float = lasers[0].dano if lasers.size() else 0.0
	Ajustes.modo_disparo = "auto"
	juego.balas.clear()
	for i in 30:
		N._armas(1.0 / 30.0)
	var auto: Array = juego.balas.filter(func(b): return b.tipo == "laser")
	comprobar(auto.size() > 0 and auto.all(func(b): return b.vel.x > 0.0), "en automático vuelve a apuntar al enemigo")
	if auto.size():
		comprobar(is_equal_approx(dano_manual, auto[0].dano * Datos.DISPARO_MANUAL_DANO), "manual hace +15%% de daño (%.1f vs %.1f)" % [dano_manual, auto[0].dano])
	Ajustes.modo_disparo = previo
	print("RESULTADO: ", "OK" if fallos == 0 else "%d FALLOS" % fallos)
	get_tree().quit(0 if fallos == 0 else 1)
