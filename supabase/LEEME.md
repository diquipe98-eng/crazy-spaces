# Activar la tabla de posiciones global (Supabase, plan gratis)

1. Crea una cuenta en https://supabase.com y un proyecto nuevo (elige la región más cercana a tus jugadores).
2. **SQL Editor → New query**: pega todo `supabase/esquema.sql` y pulsa **Run**.
3. **Authentication → URL Configuration → Site URL**: `https://diquipe98-eng.github.io/crazy-spaces/`
   (ahí vuelven los enlaces de "confirmar correo" y "olvidé mi contraseña"; el juego los lee
   al abrirse y deja la sesión iniciada o pide la contraseña nueva).
4. **Authentication → Sign In / Providers → Email**: "Confirm email"
   - **activado**: el jugador debe abrir el correo antes de entrar. El correo integrado de
     Supabase solo envía unos pocos por hora: para un juego público configura SMTP propio
     (Authentication → Emails → SMTP Settings, p. ej. Resend o Brevo, gratis).
   - **desactivado**: entra al momento; el correo solo se usa para entrar y recuperar la clave.
5. **Project Settings → API Keys**: copia la **Project URL** y la clave **publishable / anon**.
6. Ponlas en `scripts/autoload/datos.gd` (`SUPABASE_URL`, `SUPABASE_CLAVE`).
   **Nunca** pongas la clave `secret`/`service_role`: esa da acceso total.

Sin esos dos valores el juego funciona igual, solo con récords locales.

## Guardado en la nube (progreso del hangar)
Si el proyecto ya existía antes de esta función, pega `supabase/migrations/20261213000000_progreso_nube.sql`
en **SQL Editor → Run** (una vez; se puede repetir sin problema). Un proyecto nuevo ya lo trae en `esquema.sql`.

Con sesión iniciada, el juego sube chatarra, piezas, nave armada, récords y tutorial visto a la
tabla `progresos` y los baja al entrar desde otro dispositivo (web, itch.io, móvil). Reglas al combinar:
piezas, tutorial y récords se suman; chatarra y nave armada, la copia más reciente; lo jugado como
invitado se suma a la cuenta una sola vez; el progreso de otra cuenta del mismo dispositivo no se mezcla.
Sin la tabla, el juego sigue funcionando y no sube nada.

**Plan gratis:** Supabase pausa el proyecto tras ~1 semana sin actividad y la tabla deja de
responder ("SIN CONEXIÓN"). Se reactiva en el panel de Supabase → el proyecto → **Restore project**.

## Qué guarda
- `perfiles`: nombre, nave favorita, fecha de alta.
- `partidas`: puntaje, tiempo, nivel, jefes y nave de cada partida enviada.
- El juego solo escribe a través de `registrar_partida`, que rechaza puntajes imposibles
  y envíos seguidos (menos de 15 s). Como el juego corre en el dispositivo del jugador,
  alguien con conocimientos podría falsear un puntaje creíble; si pasa, se borra la fila
  desde **Table Editor → partidas**.

## Probar sin Supabase
`tests/servidor_falso.py` imita estas funciones:
```
python3 tests/servidor_falso.py 8790 &
flatpak run org.godotengine.Godot --path . res://tests/prueba_red.tscn -- --servidor=http://127.0.0.1:8790 --clave=clave-falsa
python3 tests/servidor_falso.py 8791 --confirmar &     # con "Confirm email"
flatpak run org.godotengine.Godot --path . res://tests/prueba_correo.tscn -- --servidor=http://127.0.0.1:8791 --clave=clave-falsa
```

## Marcadores (todos los pilotos)

El inicio muestra el TOP 10 (`top10()`) y la pantalla MARCADORES lista a **todos** los
pilotos registrados por páginas de 10 (`ranking(p_desde, p_cantidad)`), incluidos los que
aún no juegan, al final y sin puntaje. `posicion_de(p_id)` sirve para el botón MI PUESTO.
Si ya habías ejecutado `esquema.sql` antes, vuelve a ejecutarlo completo: no borra datos.
