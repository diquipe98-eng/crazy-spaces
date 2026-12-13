extends Node
## Guardado en la nube contra tests/servidor_falso.py:
##   python3 tests/servidor_falso.py 8791 &
##   godot --headless --path . res://tests/prueba_nube.tscn -- --servidor=http://127.0.0.1:8791 --clave=clave-falsa
## Simula dos dispositivos y dos cuentas. Guarda y restaura los archivos locales reales.

var fallos := 0
var _copias := {}

func _ok(c: bool, que: String) -> void:
	print(("  ✓ " if c else "  ✗ ") + que)
	if not c:
		fallos += 1

func _respaldar() -> void:
	for r in [Progreso.RUTA, Red.RUTA_SESION]:
		_copias[r] = FileAccess.get_file_as_bytes(r) if FileAccess.file_exists(r) else null

func _restaurar() -> void:
	for r in _copias:
		if _copias[r] == null:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(r))
		else:
			var f := FileAccess.open(r, FileAccess.WRITE)
			f.store_buffer(_copias[r])

## Un dispositivo nuevo: progreso de invitado vacío, sin sesión.
func _dispositivo_nuevo() -> void:
	Red.salir()
	Progreso.registros = []
	Progreso._vaciar()
	Progreso.cuenta = ""
	Progreso.actualizado = 0.0
	Progreso._validar_hangar()

func _nube() -> Dictionary:
	var r := await Red._rpc("cargar_progreso", {}, true)
	return r.datos if r.ok and typeof(r.datos) == TYPE_DICTIONARY else {}

func _ready() -> void:
	_respaldar()
	Progreso.guardado_activo = true
	var n := str(randi() % 100000)
	var a_mail := "a%s@prueba.test" % n
	var b_mail := "b%s@prueba.test" % n

	# 1. invitado con progreso crea su cuenta: el progreso sube a la nube
	_dispositivo_nuevo()
	Progreso.banco = 100
	Progreso.piezas = {"vortex_casco": true}
	Progreso.registrar(5000, 200.0, 8, 1)
	var r := await Red.registrar(a_mail, "NUBE_A" + n.substr(0, 4), "Prueba-123456")
	_ok(r.ok and Red.conectado() and Red.nube_lista, "cuenta A creada y progreso sincronizado")
	var nube := await _nube()
	_ok(int(nube.get("banco", -1)) == 100 and "vortex_casco" in nube.get("piezas", []), "la nube tiene banco 100 y la pieza comprada")
	_ok(int(nube.get("mejor_puntaje", 0)) == 5000, "la nube tiene el récord")

	# 2. otro dispositivo con 30 de chatarra de invitado entra con A: se suman una vez
	_dispositivo_nuevo()
	Progreso.banco = 30
	Progreso.guardar()
	r = await Red.entrar(a_mail, "Prueba-123456")
	_ok(r.ok, "entra con A en el segundo dispositivo")
	_ok(Progreso.banco == 130, "invitado + nube = 130 (es %d)" % Progreso.banco)
	_ok(Progreso.piezas.has("vortex_casco") and Progreso.mejor_puntaje == 5000, "recupera la pieza y el récord")
	_ok(Progreso.cuenta == Red.uid, "el progreso queda ligado a la cuenta")
	# volver a sincronizar no vuelve a sumar
	await Red.sincronizar_progreso()
	_ok(Progreso.banco == 130, "sincronizar otra vez no duplica la chatarra")

	# 3. gasta: el cambio sube solo (agrupado a los ~2 s)
	Progreso.banco = 50
	Progreso.guardar()
	await get_tree().create_timer(3.0).timeout
	nube = await _nube()
	_ok(int(nube.get("banco", -1)) == 50, "el gasto se sube solo (nube: %s)" % str(nube.get("banco")))

	# 4. otra cuenta en el mismo dispositivo: no hereda el progreso de A
	Red.salir()
	r = await Red.registrar(b_mail, "NUBE_B" + n.substr(0, 4), "Prueba-123456")
	_ok(r.ok and Red.conectado(), "cuenta B creada")
	_ok(Progreso.banco == 0 and not Progreso.piezas.has("vortex_casco"), "B empieza sin el progreso de A")

	# 5. vuelve A: recupera lo suyo de la nube
	Red.salir()
	r = await Red.entrar(a_mail, "Prueba-123456")
	_ok(Progreso.banco == 50 and Progreso.piezas.has("vortex_casco"), "A recupera banco 50 y su pieza (banco %d)" % Progreso.banco)

	# 6. sin sesión no se intenta subir nada
	Red.salir()
	_ok(not Red.nube_lista, "al salir se deja de subir")

	_restaurar()
	print("FALLOS: %d" % fallos)
	get_tree().quit(1 if fallos else 0)
