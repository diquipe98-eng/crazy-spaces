extends Node
## Piezas de nave: las plantillas se reconstruyen exactas, la compra descuenta del
## banco, las mezclas combinan rasgos y una nave mezclada juega sin errores.
##   godot --headless --path . res://tests/prueba_piezas.tscn
var fallos := 0

func comprobar(c: bool, m: String) -> void:
	print("  ✓ " if c else "  ✗ ", m)
	if not c:
		fallos += 1

func _ready() -> void:
	Progreso.guardado_activo = false
	Progreso.saltar_tutorial()
	# 1) cada plantilla = sus 4 piezas
	var iguales := true
	for n in Datos.NAVES:
		var c := Datos.combinar(Datos.diseno_de_plantilla(n.id))
		for k in n.mod:
			if not is_equal_approx(float(c.mod.get(k, -1)), float(n.mod[k])):
				iguales = false
				print("    %s: %s %s != %s" % [n.id, k, c.mod.get(k), n.mod[k]])
		if c.inicio != n.get("inicio", []) or c.nombre != n.nombre:
			iguales = false
			print("    %s: inicio/nombre distintos" % n.id)
	comprobar(iguales, "las 10 plantillas se reconstruyen exactas con sus piezas")
	# 2) precios y compra
	comprobar(Datos.pieza("drift_arma").precio == 0, "las piezas de NOVA son gratis")
	var p := Datos.pieza("eclipse_arma")
	comprobar(p.precio > Datos.pieza("comet_arma").precio, "las piezas avanzadas cuestan más (%d)" % p.precio)
	Progreso.mejor_puntaje = 0
	Progreso.piezas = {}
	Progreso.banco = p.precio - 1
	comprobar(not Progreso.comprar_pieza("eclipse_arma"), "sin chatarra suficiente no se compra")
	Progreso.banco = p.precio + 5
	comprobar(Progreso.comprar_pieza("eclipse_arma") and Progreso.banco == 5, "comprar descuenta del banco")
	comprobar(Progreso.pieza_disponible("eclipse_arma") and not Progreso.pieza_disponible("eclipse_alas"), "solo la pieza comprada queda disponible")
	Progreso.mejor_puntaje = 1600
	comprobar(Progreso.pieza_disponible("spectra_alas"), "una plantilla desbloqueada por récord regala sus piezas")
	comprobar(Progreso.depositar(30, 4000) == 50 and Progreso.banco == 55, "al terminar: chatarra + puntaje/200 al banco")
	# 3) mezcla
	var d := {"casco": "vortex_casco", "alas": "spectra_alas", "motor": "comet_motor", "arma": "eclipse_arma"}
	var c := Datos.combinar(d)
	comprobar(c.nombre == "DISEÑO PROPIO" and c.inicio == ["drone"] and is_equal_approx(c.mod.crit, 0.12) and is_equal_approx(c.mod.dano, pow(1.45, 0.7) * pow(1.1, 0.3)), "la mezcla combina rasgos (%s)" % c.rasgo)
	var k := Ensamblador.registrar(d)
	var tex := Datos.tex(k)
	comprobar(tex != null and tex.get_height() >= Ensamblador.imagen_pieza("drift_casco").get_width() * 0.6 and tex.get_height() <= Ensamblador.imagen_pieza("drift_casco").get_width(), "la nave mezclada tiene textura (%s)" % str(tex.get_size()))
	comprobar(Datos.silueta(k) != null, "y silueta de impacto")
	# 4) jugar con la mezcla
	Progreso.piezas = {"vortex_casco": true, "spectra_alas": true, "comet_motor": true, "eclipse_arma": true}
	Progreso.equipar_diseno(d)
	comprobar(Progreso.diseno == d and Progreso.nave_equipada == "vortex", "equipar guarda el diseño (nave del casco: %s)" % Progreso.nave_equipada)
	var juego = load("res://scenes/juego.tscn").instantiate()
	add_child(juego)
	juego.set_process(false)
	await get_tree().process_frame
	juego.nueva_partida()
	juego.estado = "jugando"
	comprobar(juego.N.drones == 1 and is_equal_approx(juego.N.critico, 0.12), "la nave en juego tiene los rasgos (dron %d, crítico %.2f)" % [juego.N.drones, juego.N.critico])
	for i in 600:
		juego.N.inv = 1.0
		juego.actualizar(1.0 / 30.0)
		if juego.estado == "mejora":
			juego.estado = "jugando"
	comprobar(juego.bajas > 0, "20 s de partida con la nave mezclada (%d bajas)" % juego.bajas)
	print("RESULTADO: ", "OK" if fallos == 0 else "%d FALLOS" % fallos)
	get_tree().quit(0 if fallos == 0 else 1)
