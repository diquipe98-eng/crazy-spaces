extends Node
## Progreso persistente: récords y nave equipada (user://progreso.cfg).

const RUTA := "user://progreso.cfg"

var mejor_puntaje := 0
var mejor_tiempo := 0.0
var nave_equipada := "drift"
var registros: Array = []   ## [{puntaje, tiempo, nivel, jefes, nave, subido}] ordenados, máximo 5
                            ## subido = ya está en la tabla global (o se jugó con sesión)
var tutorial: Dictionary = {}   ## ventanas de tutorial ya vistas (id -> true)
var piloto := ""                ## nombre elegido en la bienvenida ("" = primera vez)
var banco := 0                  ## chatarra guardada entre partidas (se gasta en piezas)
var piezas: Dictionary = {}     ## piezas compradas (id -> true)
var diseno: Dictionary = {}     ## nave armada: ranura -> id de pieza
var actualizado := 0.0          ## hora (unix) del último cambio: decide qué copia es más nueva
var cuenta := ""                ## id de la cuenta con la que se combinó este progreso ("" = invitado)

func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(RUTA) == OK:
		mejor_puntaje = c.get_value("records", "puntaje", 0)
		mejor_tiempo = c.get_value("records", "tiempo", 0.0)
		registros = c.get_value("records", "lista", [])
		nave_equipada = c.get_value("hangar", "nave", "drift")
		tutorial = c.get_value("tutorial", "visto", {})
		piloto = c.get_value("perfil", "nombre", "")
		banco = c.get_value("hangar", "banco", 0)
		piezas = c.get_value("hangar", "piezas", {})
		diseno = c.get_value("hangar", "diseno", {})
		actualizado = c.get_value("nube", "actualizado", 0.0)
		cuenta = c.get_value("nube", "cuenta", "")
	_validar_hangar()

func _validar_hangar() -> void:
	if not nave_desbloqueada(nave_equipada):
		nave_equipada = "drift"
	if diseno.is_empty():
		diseno = Datos.diseno_de_plantilla(nave_equipada)   # guardados de antes de las piezas
	for r in Datos.RANURAS:
		if not pieza_disponible(String(diseno.get(r, ""))):
			diseno[r] = "drift_" + r

## "Repetir tutorial" del menú: la próxima partida vuelve a ser de aprendizaje.
func reiniciar_tutorial() -> void:
	tutorial = {}
	guardar()

## Las pruebas automáticas lo desactivan para no tocar los récords reales.
var guardado_activo := true

func guardar() -> void:
	if not guardado_activo:
		return
	var c := ConfigFile.new()
	c.set_value("records", "puntaje", mejor_puntaje)
	c.set_value("records", "tiempo", mejor_tiempo)
	c.set_value("records", "lista", registros)
	c.set_value("hangar", "nave", nave_equipada)
	c.set_value("hangar", "banco", banco)
	c.set_value("hangar", "piezas", piezas)
	c.set_value("hangar", "diseno", diseno)
	c.set_value("tutorial", "visto", tutorial)
	c.set_value("perfil", "nombre", piloto)
	actualizado = Time.get_unix_time_from_system()
	c.set_value("nube", "actualizado", actualizado)
	c.set_value("nube", "cuenta", cuenta)
	c.save(RUTA)
	Red.progreso_cambiado()   # con sesión, se sube a la nube (agrupando cambios seguidos)

# ---------------------------------------------------------------- nube
## Lo que se guarda en la nube (Red.subir_progreso).
func datos_nube() -> Dictionary:
	return {"v": 1, "actualizado": actualizado, "banco": banco, "piezas": piezas.keys(),
		"diseno": diseno, "nave": nave_equipada, "mejor_puntaje": mejor_puntaje,
		"mejor_tiempo": mejor_tiempo, "registros": registros, "tutorial": tutorial.keys()}

## Junta el progreso de la nube con el de este dispositivo al entrar con la cuenta `id`.
## Piezas, tutorial y récords se suman (nunca se pierde nada). Chatarra y nave armada:
## la copia más reciente; el progreso de invitado se suma a la cuenta una sola vez.
## Si el progreso local era de otra cuenta, no se mezcla: se usa el de la nube.
func combinar(remoto: Dictionary, id: String) -> void:
	var otra_cuenta := cuenta != "" and cuenta != id
	if otra_cuenta:
		_vaciar()
	var invitado := cuenta == "" and not otra_cuenta
	if not remoto.is_empty():
		var mas_nuevo := float(remoto.get("actualizado", 0.0)) > actualizado
		if invitado:
			banco += int(remoto.get("banco", 0))
		elif mas_nuevo:
			banco = int(remoto.get("banco", 0))
		if mas_nuevo or invitado and piezas.is_empty():
			var d = remoto.get("diseno", {})
			if typeof(d) == TYPE_DICTIONARY and not d.is_empty():
				diseno = d
			nave_equipada = String(remoto.get("nave", nave_equipada))
		for k in remoto.get("piezas", []):
			piezas[String(k)] = true
		for k in remoto.get("tutorial", []):
			tutorial[String(k)] = true
		mejor_puntaje = maxi(mejor_puntaje, int(remoto.get("mejor_puntaje", 0)))
		mejor_tiempo = maxf(mejor_tiempo, float(remoto.get("mejor_tiempo", 0.0)))
		var todos := registros.duplicate()
		for r in remoto.get("registros", []):
			if typeof(r) == TYPE_DICTIONARY and not todos.any(func(x): return int(x.puntaje) == int(r.get("puntaje", -1)) and absf(float(x.tiempo) - float(r.get("tiempo", 0.0))) < 0.5):
				var copia: Dictionary = r.duplicate()
				copia["subido"] = true   # lo que viene de la nube ya pasó por esa cuenta
				todos.append(copia)
		todos.sort_custom(func(a, b): return int(a.puntaje) > int(b.puntaje))
		registros = todos.slice(0, 5)
	cuenta = id
	_validar_hangar()
	guardar()

## Progreso en blanco (para no mezclar el de otra cuenta). Se quedan el tutorial visto y
## las partidas jugadas sin sesión que aún no se subieron: son de quien está entrando ahora.
func _vaciar() -> void:
	banco = 0
	piezas = {}
	registros = registros.filter(func(r): return not r.get("subido", false))
	mejor_puntaje = 0
	mejor_tiempo = 0.0
	for r in registros:
		mejor_puntaje = maxi(mejor_puntaje, int(r.puntaje))
		mejor_tiempo = maxf(mejor_tiempo, float(r.tiempo))
	nave_equipada = "drift"
	diseno = {}
	actualizado = 0.0   # copia vacía: la de la nube manda
	cuenta = ""

func tutorial_visto(id: String) -> bool:
	return tutorial.has(id)

func marcar_tutorial(id: String) -> void:
	tutorial[id] = true
	guardar()

## Las pruebas automáticas lo usan para que no salgan las ventanas.
func saltar_tutorial() -> void:
	if piloto == "":
		piloto = "PRUEBA"
	for id in ["controles", "mecanicas", "nivel", "jefe"]:
		tutorial[id] = true

func cambiar_piloto(n: String) -> void:
	piloto = limpiar_nombre(n)
	guardar()

## Nombre que se propone la primera vez: el de la cuenta con la que entró, si no
## el usuario del sistema (escritorio) y si no uno al azar.
func nombre_sugerido() -> String:
	if Red.conectado() and Red.nombre != "":
		return Red.nombre
	for v in ["USER", "USERNAME", "LOGNAME"]:
		var n := limpiar_nombre(OS.get_environment(v))
		if n.length() >= 3 and n not in ["ROOT", "WEB_USER", "USER", "ADMIN", "ADMINISTRATOR"]:
			return n
	return ""

func nombre_al_azar() -> String:
	return "PILOTO_%04d" % (randi() % 10000)

## Mayúsculas, sin tildes, solo A-Z 0-9 _ y máximo 14 (lo mismo que acepta la tabla global).
static func limpiar_nombre(n: String) -> String:
	var s := n.strip_edges().to_upper().replace(" ", "_")
	var desde := "ÁÉÍÓÚÜÑÀÈÌÒÙÂÊÎÔÛÇ"
	var hacia := "AEIOUUNAEIOUAEIOUC"
	var out := ""
	for ch in s:
		var k := desde.find(ch)
		if k >= 0:
			ch = hacia[k]
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
	return out.substr(0, 14)

func nave_desbloqueada(id: String) -> bool:
	return mejor_puntaje >= int(Datos.nave(id).puntaje)

## Una pieza se puede equipar si se compró o si su plantilla está desbloqueada por récord.
func pieza_disponible(id: String) -> bool:
	var p := Datos.pieza(id)
	return p.id == id and (piezas.has(id) or nave_desbloqueada(String(p.nave)))

func comprar_pieza(id: String) -> bool:
	var p := Datos.pieza(id)
	if pieza_disponible(id) or banco < int(p.precio):
		return false
	banco -= int(p.precio)
	piezas[id] = true
	guardar()
	return true

func equipar_diseno(d: Dictionary) -> void:
	for r in Datos.RANURAS:
		if pieza_disponible(String(d.get(r, ""))):
			diseno[r] = d[r]
	nave_equipada = String(Datos.pieza(diseno.casco).nave)   # tabla global y récords: la del casco
	guardar()

## Clave de textura de la nave armada (para Datos.tex / Neon.sprite).
func ruta_nave() -> String:
	var plantilla := Datos.plantilla_de(diseno)
	return "res://art/naves/%s.png" % plantilla if plantilla != "" else Ensamblador.registrar(diseno)

## Al terminar una partida: la chatarra que quedó + un extra por puntaje van al banco.
func depositar(chatarra: int, puntaje: int) -> int:
	var total := maxi(0, chatarra) + puntaje / Datos.BANCO_PUNTOS_POR_CHATARRA
	banco += total
	guardar()
	return total

## Registra una partida. Devuelve true si es nuevo récord de puntaje.
func registrar(puntaje: int, tiempo: float, nivel: int, jefes: int, nave := "") -> bool:
	var nuevo := puntaje > mejor_puntaje
	mejor_puntaje = max(mejor_puntaje, puntaje)
	mejor_tiempo = max(mejor_tiempo, tiempo)
	registros.append({"puntaje": puntaje, "tiempo": tiempo, "nivel": nivel, "jefes": jefes,
		"nave": nave if nave != "" else nave_equipada, "subido": Red.conectado()})
	registros.sort_custom(func(a, b): return a.puntaje > b.puntaje)
	registros = registros.slice(0, 5)
	guardar()
	return nuevo

## Mejor partida local que aún no está en la tabla global ({} si no hay).
func record_sin_subir() -> Dictionary:
	var mejor := {}
	for r in registros:
		if not r.get("subido", false) and int(r.puntaje) > int(mejor.get("puntaje", -1)):
			mejor = r
	return mejor

func marcar_subidos() -> void:
	for r in registros:
		r["subido"] = true
	guardar()

static func formato_tiempo(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]
