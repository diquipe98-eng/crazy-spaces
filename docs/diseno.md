# Diseño de juego – Crazy Space's (port a Godot 4.7)

Roguelike de supervivencia por oleadas. Disparo automático con autoapuntado:
el jugador solo se mueve, hace dash y elige mejoras. Todos los números viven en
`scripts/autoload/datos.gd`.

## Controles
| | PC / mando | Teléfono (horizontal) |
|---|---|---|
| Mover | WASD / flechas / stick | Joystick flotante en la mitad izquierda (aparece donde tocas) **o** arrastre relativo (Ajustes → CONTROL) |
| Dash | Espacio / Enter / A | Botón DASH grande abajo a la derecha (anillo = recarga) |
| Reparar | R / X | Botón + con el costo en chatarra |
| Pausa | Esc / P / Start | Icono de pausa arriba a la derecha; salir de la app también pausa |

Opciones táctiles: sensibilidad del arrastre, tamaño del joystick, opacidad de los
controles y vibración. "CONTROLES TÁCTILES: SIEMPRE" los muestra en PC.

## Potenciadores del campo
| Potenciador | Tipo | Efecto | ¿Se acumula? | HUD |
|---|---|---|---|---|
| REPARACIÓN | instantáneo | +1 vida; si está llena: +1 escudo, y si también: +15 chatarra | No (se aplica al tocarlo) | Corazones |
| ESCUDO | carga | +1 carga; si está lleno sube la capacidad hasta 3; luego +10 chatarra | Sí, hasta 3 cargas | Barra segmentada bajo los corazones |
| SOBRECARGA | temporal | Cadencia x1.75 | Suma 8 s, tope 20 s | Icono con anillo y cuenta atrás |
| IMPULSO | temporal | Velocidad x1.4 | Suma 8 s, tope 20 s | Icono con anillo y cuenta atrás |
| IMÁN | temporal | Atrae toda la XP, chatarra y potenciadores | Suma 6 s, tope 15 s | Icono con anillo y cuenta atrás |
| PULSO NOVA | instantáneo | Onda de daño que borra balas enemigas | No | — |

Aparición: el primero a los 15 s; después cada 18–26 s, que baja a 12–18 s según
sube la amenaza. Máximo 2 en el campo; cada uno dura 15 s (parpadea los últimos 3).
El tipo se elige según lo que necesitas (más reparación si estás herido, más escudo
si no tienes, más imán si hay mucho botín). Durante un jefe sale uno cada 20 s y
solo de supervivencia (reparación, escudo, sobrecarga). Si un potenciador queda
fuera de pantalla, una flecha en el borde indica dónde está.

## Naves (cada desbloqueo es una mejora real)
| Nave | Puntos | Diferencias | Empieza con |
|---|---|---|---|
| NOVA MK.I | 0 | base | — |
| COMETA | 700 | daño x1.05, velocidad x1.12, dash cada 3.5 s | — |
| SPECTRA | 1500 | daño x1.1, cadencia x1.05, +12% crítico | — |
| VÓRTICE | 2600 | daño x1.1, cadencia x1.08, +1 vida | Dron de apoyo |
| MANTA-7 | 4100 | daño x1.18, velocidad x1.08, +20% vel. de bala, +1 vida, perfora 1 | — |
| BASTIÓN | 6000 | daño x1.2, +3 vidas, 1 escudo, velocidad x0.95 | — |
| ESPECTRO | 8200 | daño x1.25, cadencia x1.15, velocidad x1.15, dash 3.75 s, +1 vida | Satélite |
| FÉNIX | 10800 | daño x1.3, cadencia x1.1, +2 vidas, renace una vez | — |
| LEVIATÁN | 14200 | daño x1.38, cadencia x1.12, +2 vidas, 1 escudo | Misiles |
| ECLIPSE | 18500 | daño x1.45, cadencia x1.2, velocidad x1.1, +2 vidas, 1 escudo, +8% crítico | Cañón múltiple + Nova |

El hangar muestra barras comparables, el rasgo y las armas iniciales.

## Mejoras por nivel (fórmulas en `Nave.stat_*`)
Cada tarjeta muestra el cambio real ("DAÑO 18 → 21"). Medido con `tests/prueba_mejoras.tscn`
(daño en 30 s): todas suben al menos un 12% por nivel en su caso de uso.
| Arma | Por nivel |
|---|---|
| Cañón múltiple | +1 cañón paralelo que converge en el blanco; daño total x1.0 / 1.6 / 2.2 / 2.8 / 3.4 |
| Dron de apoyo | +1 dron, cada uno con su blanco; daño 0.5+0.1n, recarga 0.62−0.07n s |
| Misiles | salva de n misiles a blancos distintos; daño 1.5+0.25n, área 38+10n |
| Satélite (bolas de energía) | n orbes de radio 4.5+1.5n en órbita 46+10n; golpean, empujan y destruyen balas |
| Pulso nova | radio 120+32n, daño 1.4+0.6n, cada 7.5−0.9n s, empuja |
| Bomba | vuela al grupo más denso; radio 80+16n, daño 1.1+0.55n, cada 8.4−1.3n s (2 bombas en nv 3) |
| Núcleo inestable | explosión en cadena de radio 50+16n (los eslabones lejanos pierden fuerza) |
| Mira de precisión | +10% crítico y +0.25 al multiplicador crítico |

Los impactos empujan a los enemigos según su masa (coloso x3, artillero x1.6, élite x2).

## Etapas: la dificultad se duplica con cada jefe
Etapa = jefes derrotados. Valores en `Datos.ETAPA_*`, medidos con `tests/prueba_jefes.tscn`.
- **Jefes:** balas por ataque x1.25, ritmo x1.2 y duración x1.35 por etapa, más una
  "densidad" propia de cada jefe. Balas que hay que esquivar en el duelo (mismo daño del jugador):
  CENTINELA 428 → MECÁNICO 955 → COLMENA 2415 → OVERLORD 4594 → VACÍO ~9500.
  Después del quinto (vuelta Ω) los topes de densidad (x8) y duración (x3) la frenan.
- **Oleadas:** las lleva el director de presión (abajo): cada etapa suma +14 enemigos buscados
  y +15% de vida; el resto de la dureza depende de tu daño, no del reloj.
- **Razas por etapa:** 1 Saqueador + Tejedora · 2 +Artillero · 3 +Picador · 4 +Coloso.
  Al empezar cada etapa se anuncia "¡NUEVA AMENAZA!" y cada raza estrena uno de sus 5 modelos.

## Director de presión (`juego.gd`, valores `Datos.DIR_*`)
Antes la vida enemiga crecía solo con el tiempo y la etapa y había un tope fijo de 64 enemigos:
una build fuerte vaciaba la arena (sin presión) y una débil se ahogaba en esponjas.
- **Vida según tu poder:** `vida = vida_tipo · (poder / 37)^0.75 · (1 + 0.06·min + 0.15·etapa)`.
  `poder` es tu `dps_estimado()` suavizado (~15 s de retraso: justo después de mejorar arrasas).
  Exponente 0.75: duplicar tu daño da enemigos x1.68 más duros, así que mejorar se sigue notando.
- **Enemigos vivos buscados:** `8 + 6·min + 14·etapa`, hasta el 90% del tope
  (140 en PC, 100 en web/teléfono). Se reponen cada ~0.3 s en grupos según lo que falte.
- **Ciclos de tensión (cada 45 s, desde el segundo 40):** la cantidad buscada sube de x0.65 a x1.15
  durante 33 s; entonces llega la **HORDA** (anillo de 10 + 5·etapa + 2·min naves que entra por todos
  los lados) y sigue un respiro de 12 s con x0.45.
- Medido con `tests/prueba_presion.tscn` (bot de 15 min, tabla cada 30 s) y
  `tests/prueba_rendimiento.tscn` (etapa 4 con todo al máximo: antes ~30 enemigos y la arena vacía,
  ahora 65+ y ~17 bajas/s).

## Rendimiento
- Balas del jugador y enemigas, y el humo, se dibujan con texturas ya compuestas (`Generador.proyectil_compuesto`,
  `bala_enemiga`, `disco`), horneadas al cargar (`Dibujo.precalentar`, que también carga los sprites
  enemigos y sus siluetas para que no haya tirones en plena horda).
- Nada fuera de pantalla se dibuja (`Dibujo.vista`) ni crea partículas.
- Rejilla espacial de enemigos (`_rehacer_rejilla`, celdas de 96): colisiones de balas y separación
  entre enemigos solo miran a los vecinos.
- Partículas: se reciclan en anillo al llegar al tope y se crean menos cuando está casi lleno.

## Bomba (habilidad) y drones
- La Bomba de fragmentación ya no es automática: E / clic derecho (al cursor) / botón Y del mando,
  o el botón BOMBA del teléfono (arrastrar para apuntar y soltar; toque corto = automático).
  Sin apuntar va hacia donde te mueves, o al grupo más denso si estás quieto. 1 carga por nivel.
- Los drones priorizan a quien te atacó en los últimos 3.5 s desde un flanco que el cañón no cubre.

## Tabla de posiciones global
Supabase (cuentas + base de datos). Instrucciones en `supabase/LEEME.md`.
Menú → RÉCORDS: Top 10 global (tocar un piloto abre su perfil), mis récords locales,
crear piloto / entrar / cerrar sesión. Al perder, la partida se envía sola y se muestra el puesto.
Sin conexión se ve la última tabla guardada y las partidas se envían después.

## Tutorial de primera vez (`scripts/ui/tutorial.gd`)
Solo en la PRIMERA partida del jugador (al terminarla o reiniciarla se da por hecho).
CÓMO JUGAR → JUGAR CON TUTORIAL lo repite. Ventanas separadas, cada una cuando esa mecánica entra en juego
(el juego se congela mientras están abiertas). Estilo de `referencias/Guía neón…png`:
etiqueta "TUTORIAL n/4", título en dos colores, cápsula de subtítulo y tarjetas
numeradas con una ilustración animada y una frase corta. El texto cambia entre teclado y táctil.
| Ventana | Cuándo | Tarjetas |
|---|---|---|
| Controles básicos | al empezar la primera partida | mueve, dispara (automático), esquiva (dash) |
| Mecánicas de juego | a los 12 s | cristales de XP, chatarra, reparar (R / botón +), cápsulas |
| Subir de nivel | primer nivel, encima de las tarjetas | elegir y rareza, niveles de mejora, reroll / reparar |
| Combate de jefe | cuando el primer jefe termina de entrar | arena, leer ataques, fase 2 y recompensa |
SALTAR TUTORIAL marca todas como vistas (se guarda en `progreso.cfg`, sección `tutorial`).
El botón CÓMO JUGAR del menú abre las 4 como guía con ANTERIOR / SIGUIENTE.
Principios aplicados: enseñar en contexto, una habilidad a la vez, frases cortas, siempre saltable
y con la ayuda disponible después.

## Efectos
Explosiones por capas (fogonazo, fuego, onda de calor, humo, chispas, brasas, escombros y
el sprite del enemigo partido en 4 trozos). Las grandes encadenan explosiones secundarias
y un fogonazo de pantalla. Cada explosión pide sacudida según su tamaño; la sacudida
usa "trauma" (ruido suave + leve giro) y se regula en Ajustes → SACUDIDA.
Escudo de plasma: panal hexagonal que gira, una placa por carga y una onda que sale del
punto del impacto (además empuja a los enemigos cercanos y borra balas).

## Jefes
- Cinco jefes en orden de dificultad, cada uno con su movimiento:
  | Jefe | ★ | Movimiento | Ataques propios |
  |---|---|---|---|
  | CENTINELA | 1 | barrido lento de lado a lado | abanico, barrera con hueco |
  | JEFE MECÁNICO | 2 | recorre un ocho | misiles, embestida |
  | REINA COLMENA | 3 | rodea la arena y cambia de sentido | invoca esbirros, lluvia ácida |
  | OVERLORD | 4 | persigue tu posición | embestidas, espiral |
  | NÚCLEO DEL VACÍO | 5 | se desvanece y reaparece (avisa con un brillo) | estallido al reaparecer, barrera |
  Después del quinto el ciclo se repite con +8% de agresividad por vuelta (nombre "Ω2", "Ω3"…).
  Sprites de los jefes nuevos: `tools/generar_jefes.py`.
- Primer jefe a los 90 s (si el jugador aún no tiene nivel 3 y 22 bajas, espera
  hasta 20 s más). Después, uno cada 120 s. 
- La vida se calcula con el daño real que construiste para un duelo de ~40 s.
- Movimiento: patrulla en la parte alta de la arena con un resorte amortiguado,
  se inclina al desplazarse y flota. En fase 2 (55% de vida) es más rápido y amplio.
- Avisos **sin líneas**: antes de atacar frena, tiembla, se ilumina y las bocas de
  fuego que van a disparar absorben chispas; el nombre del ataque aparece debajo.
  El blanco se fija 0.25 s antes de disparar, así que moverse en el último momento
  sirve para esquivar.
- Embestida: toma impulso hacia atrás, carga con imágenes residuales, impacta con
  un anillo de balas y regresa a su altura.
- Al morir: cadena de explosiones, la música pasa al siguiente sector y eliges una
  mejora con probabilidades de rareza de jefe (20/50/30).

## Música adaptativa
Menú → sector 1 → (jefe fase 1 → fase 2 "Climax") → sector 2 → … Las pistas de
sector rotan tras cada jefe. En pausa y en la elección de mejora la música se
apaga con un filtro paso bajo en lugar de cortarse.

## Pruebas
```
flatpak run org.godotengine.Godot --headless --path . res://tests/prueba.tscn --fixed-fps 30
flatpak run org.godotengine.Godot --path . res://tests/captura.tscn --fixed-fps 30 -- --tactil
flatpak run org.godotengine.Godot --path . res://tests/captura_menu.tscn
flatpak run org.godotengine.Godot --headless --path . res://tests/prueba_jefes.tscn
flatpak run org.godotengine.Godot --headless --path . res://tests/prueba_mejoras.tscn
flatpak run org.godotengine.Godot --headless --path . res://tests/prueba_tutorial.tscn
flatpak run org.godotengine.Godot --headless --path . res://tests/prueba_presion.tscn --fixed-fps 30
flatpak run org.godotengine.Godot --path . res://tests/prueba_rendimiento.tscn -- --etapa=3 --segundos=20
python3 tests/servidor_falso.py 8790 & flatpak run org.godotengine.Godot --headless --path . res://tests/prueba_red.tscn -- --servidor=http://127.0.0.1:8790 --clave=clave-falsa
```
La primera juega una partida automática y comprueba potenciadores (acumulación y
topes), aparición/fases/derrota del jefe, recompensas, topes de rendimiento y el
fin de partida. Las otras guardan capturas en `user://capturas/`.

## Hangar por piezas y banco
- Cada nave es un diseño de 4 piezas (casco, alas, motor, arma); las 10 naves de antes son
  plantillas: batir su récord regala sus piezas. Las demás se compran con chatarra del banco
  (al terminar una partida se deposita la chatarra + 1 por cada 200 puntos).
- Rasgos por ranura en `Datos.RASGOS_RANURA`; precios `PRECIO_PIEZA_*` y `PRECIO_RANURA`.
- `Ensamblador` compone la textura (`nave://casco,alas,motor,arma`) desde `art/piezas/`.

## Disparo manual
- Ajustes → DISPARO: AUTOMÁTICO o MANUAL (+15 % de daño). Manual: ratón (clic izq.),
  stick derecho + gatillo, o joystick derecho en táctil.

## Arte 3D prerenderizado (estilo híbrido: naves y entorno en 3D, interfaz en pixel art)
> Estado: Diego descartó las naves, enemigos y jefes 3D por código (se ven pobres). El juego
> usa el pixel art de siempre para ellos; sus renders quedaron en `tools/blender/salida/`.
> Siguen en uso los asteroides, planetas y el fondo nuevo.

## Jefes procedurales (scripts/juego/jefe_arte.gd)
- Pixel art pintado por código al cargar (~0,2 s por jefe): luz arriba-izquierda, rampas de
  5 tonos con cambio de matiz, sombra proyectada entre piezas, juntas, remaches, rejillas,
  contorno selectivo; se amplía x4 al tamaño del sprite viejo (las bocas de Datos.JEFES valen).
- Piezas animadas: torretas que apuntan al jugador, alas que baten (reina), aro de púas que
  gira (vacío), llamas, luces que laten en secuencia, núcleo que pulsa; todo más rápido en fase 2.
- Fase 2: textura "jefe://<id>/2" con boquetes al rojo y grietas, que echan humo y chispas.
- Revisar sin jugar: `godot --headless --path . res://tests/volcar_jefes.tscn -- <carpeta>`.
- `tools/blender/naves3d.py`: naves modulares por código → `art/piezas/<plantilla>_<ranura>.png`
  (2 px por unidad, lienzo 96 unidades) y con `--enemigos` → `art/enemigos3d/<tipo>_<n>.png`
  (morro hacia abajo). `--prueba` deja la nave entera en `tools/blender/salida/`.
- `tools/blender/entorno3d.py`: asteroides (roca, hielo, duro con vetas = no se rompe) y
  6 planetas de fondo (uno por etapa) → `art/entorno/`.
- Regenerar: `flatpak run --filesystem=/media/diego/COSAS org.blender.Blender -b --factory-startup -P "<ruta absoluta>/tools/blender/naves3d.py" -- [--enemigos]`
  (la ruta lleva espacio: entre comillas) y luego `godot --headless --path . --import`.
- Si falta un PNG 3D el juego usa el pixel art viejo (`Datos.ruta_enemigo`, `_cargar_asteroides`).
- Fondo (`fondo.gd` + `shaders/nebulosa.gdshader`): nebulosa fBm con paleta por etapa
  (transición de 3 s), planeta de la etapa, estrellas en 3 capas y polvo. 4 octavas en web/móvil.
- `tools/blender/jefes3d.py`: los 5 jefes → `art/jefes3d/<id>.png`, con las MISMAS medidas en
  píxeles que el pixel art, para que las bocas de fuego de `Datos.JEFES` sigan valiendo
  (`Datos.ruta_jefe`). Si mueves una boca en Datos, mueve la luz/cañón en el script.
- Probar un jefe con foto: `prueba_rendimiento.tscn -- --etapa=<0..4> --jefe --foto=<ruta.png> --foto_t=8`.

## Mejoras: pactos y evoluciones
- **Pactos** (rareza 3, roja): gran ventaja con un precio que cambia la partida. Salen poco al
  subir de nivel (4 %) y bastante tras un jefe (22 %). Uno de cada por partida.
  Cañón de cristal, Gatillo loco, Blindaje pesado, Contrato de avaricia, Sangre fría,
  Último aliento (se activa/desactiva solo al quedar con 1 vida) y Núcleo caótico
  (cada mejora trae una común gratis, +30 % de enemigos).
- **Evoluciones** (rareza 4, dorada): arma al máximo + su compañera (`req`). Cuando hay una
  disponible ocupa siempre la primera carta. Láser+crítico, dron+cadencia, orbe+escudo,
  nova+imán, misil+núcleo inestable, bomba+velocidad. Multiplicadores en `Nave.*_mult`.
- Robo de vida: +4 % por nivel pero como mucho 1 curación cada `ROBO_VIDA_ESPERA` (3 s).
- Avaricia y Núcleo caótico tocan al director (`vida_enemigos_mult`, `enemigos_mult`).
- Prueba: `tests/prueba_pactos.tscn`.
