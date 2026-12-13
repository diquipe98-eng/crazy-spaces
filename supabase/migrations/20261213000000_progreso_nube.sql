-- Guardado en la nube: el progreso del hangar (chatarra, piezas, nave armada, récords
-- y tutorial) de cada piloto, para seguir en cualquier dispositivo (web, itch.io, móvil).
-- Pegar en Supabase → SQL Editor → Run. Se puede ejecutar más de una vez.

create table if not exists public.progresos (
  jugador uuid primary key references auth.users (id) on delete cascade,
  datos jsonb not null default '{}'::jsonb,
  actualizado timestamptz not null default now()
);
alter table public.progresos enable row level security;
-- sin políticas: nadie lee ni escribe la tabla directamente, solo con las funciones de abajo,
-- y cada una usa auth.uid(): un piloto solo puede tocar su propio progreso.

create or replace function public.guardar_progreso(p_datos jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'sin sesión';
  end if;
  if jsonb_typeof(p_datos) <> 'object' or octet_length(p_datos::text) > 32000 then
    raise exception 'progreso no válido';
  end if;
  insert into public.progresos (jugador, datos, actualizado)
  values (auth.uid(), p_datos, now())
  on conflict (jugador) do update set datos = excluded.datos, actualizado = now();
end $$;

create or replace function public.cargar_progreso() returns jsonb
language sql stable security definer set search_path = public as $$
  select datos from public.progresos where jugador = auth.uid();
$$;

revoke all on function public.guardar_progreso(jsonb) from public, anon;
revoke all on function public.cargar_progreso() from public, anon;
grant execute on function public.guardar_progreso(jsonb) to authenticated;
grant execute on function public.cargar_progreso() to authenticated;
