-- ⚠️ Como es mock (todavía sin Twilio real), limpiamos outbox para no pelear con constraints viejas
delete from public.notifications_outbox;

-- Sacamos dedupe viejo (por sesión+evento)
drop index if exists public.uq_outbox_session_event;

-- Agregamos destinatario (fan-out)
alter table public.notifications_outbox
  add column if not exists recipient_user_id uuid,
  add column if not exists recipient_phone_e164 text;

-- La tabla está vacía por el delete, así que podemos exigir recipient_user_id sin romper datos
alter table public.notifications_outbox
  alter column recipient_user_id set not null;

-- Dedupe nuevo: 1 notif por alumno por evento
create unique index if not exists uq_outbox_session_user_event
on public.notifications_outbox (session_id, recipient_user_id, event_type);

-- Actualizamos motor: ahora encola una notificación por booking (destinatario)
create or replace function public.process_cutoffs(p_limit int default 50)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_processed int := 0;
  r record;
  v_booked int;
  v_new_status text;
  v_event_type text;
begin
  for r in
    select s.id, s.capacity, s.min_required, s.starts_at, s.cutoff_at
    from public.sessions s
    where s.status = 'scheduled'
      and s.cutoff_at <= now()
    order by s.cutoff_at asc
    limit p_limit
    for update skip locked
  loop
    select count(*) into v_booked
    from public.bookings b
    where b.session_id = r.id;

    if v_booked >= r.min_required then
      v_new_status := 'confirmed';
      v_event_type := 'session_confirmed';
    else
      v_new_status := 'cancelled';
      v_event_type := 'session_cancelled';
    end if;

    update public.sessions
    set status = v_new_status,
        decided_at = now()
    where id = r.id
      and status = 'scheduled';

    if not found then
      continue;
    end if;

    -- Fan-out: una notificación por cada alumno reservado
    insert into public.notifications_outbox (session_id, recipient_user_id, recipient_phone_e164, event_type, payload)
    select
      r.id as session_id,
      b.user_id as recipient_user_id,
      p.phone_e164 as recipient_phone_e164,
      v_event_type as event_type,
      jsonb_build_object(
        'session_id', r.id,
        'event_type', v_event_type,
        'new_status', v_new_status,
        'booked', v_booked,
        'capacity', r.capacity,
        'min_required', r.min_required,
        'starts_at', r.starts_at,
        'cutoff_at', r.cutoff_at,
        'recipient_user_id', b.user_id,
        'recipient_phone_e164', p.phone_e164
      ) as payload
    from public.bookings b
    left join public.profiles p on p.id = b.user_id
    where b.session_id = r.id
    on conflict (session_id, recipient_user_id, event_type) do nothing;

    v_processed := v_processed + 1;
  end loop;

  return v_processed;
end;
$$;

grant execute on function public.process_cutoffs(int) to authenticated;
