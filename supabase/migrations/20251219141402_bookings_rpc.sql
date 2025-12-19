-- RPC: reservar / cancelar con validaciones y control de cupo
-- Nota: SECURITY DEFINER para poder contar bookings respetando reglas, sin abrir SELECT global a alumnos.

create or replace function public.book_session(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_capacity int;
  v_status text;
  v_cutoff timestamptz;
  v_count int;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  -- Bloqueo fila de session para evitar race conditions (cupo)
  select capacity, status, cutoff_at
    into v_capacity, v_status, v_cutoff
  from public.sessions
  where id = p_session_id
  for update;

  if not found then
    raise exception 'Session not found';
  end if;

  if v_status <> 'scheduled' then
    raise exception 'Session not schedulable';
  end if;

  if now() >= v_cutoff then
    raise exception 'Cutoff passed';
  end if;

  select count(*) into v_count
  from public.bookings
  where session_id = p_session_id;

  if v_count >= v_capacity then
    raise exception 'Session full';
  end if;

  insert into public.bookings (session_id, user_id)
  values (p_session_id, v_user_id)
  on conflict (session_id, user_id) do nothing;

  -- si no insertó, ya estaba reservada (idempotente)
  return;
end;
$$;

create or replace function public.cancel_session_booking(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Not authenticated';
  end if;

  delete from public.bookings
  where session_id = p_session_id
    and user_id = v_user_id;

  return;
end;
$$;

-- Permitir ejecutar a usuarios autenticados
grant execute on function public.book_session(uuid) to authenticated;
grant execute on function public.cancel_session_booking(uuid) to authenticated;
