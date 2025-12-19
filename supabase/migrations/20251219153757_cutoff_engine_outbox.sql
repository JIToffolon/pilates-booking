-- 1) Campo para auditoría simple en sessions
alter table public.sessions
add column if not exists decided_at timestamptz;

create index if not exists idx_sessions_status_cutoff
on public.sessions (status, cutoff_at);

-- 2) Outbox de notificaciones (mock). Dedupe por (session_id, event_type)
create table if not exists public.notifications_outbox (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),

  session_id uuid not null references public.sessions(id) on delete cascade,

  -- Tipos de evento (por ahora dos; luego sumamos más si hace falta)
  event_type text not null check (event_type in ('session_confirmed', 'session_cancelled')),

  -- Payload para el provider (Twilio más adelante)
  payload jsonb not null default '{}'::jsonb,

  -- Estado de envío (mock primero)
  delivery_status text not null default 'pending'
    check (delivery_status in ('pending', 'sent', 'failed')),

  sent_at timestamptz,
  last_error text
);

-- Dedupe duro: no puede haber dos notifs del mismo tipo para la misma sesión
create unique index if not exists uq_outbox_session_event
on public.notifications_outbox (session_id, event_type);

-- RLS
alter table public.notifications_outbox enable row level security;

-- Admin puede leer (y eventualmente marcar sent/failed en el futuro)
drop policy if exists "outbox_admin_select" on public.notifications_outbox;
create policy "outbox_admin_select"
on public.notifications_outbox for select
to authenticated
using (public.is_admin());

drop policy if exists "outbox_admin_update" on public.notifications_outbox;
create policy "outbox_admin_update"
on public.notifications_outbox for update
to authenticated
using (public.is_admin())
with check (public.is_admin());

-- No permitimos insert/delete directo desde clientes
drop policy if exists "outbox_no_insert" on public.notifications_outbox;
create policy "outbox_no_insert"
on public.notifications_outbox for insert
to authenticated
with check (false);

drop policy if exists "outbox_no_delete" on public.notifications_outbox;
create policy "outbox_no_delete"
on public.notifications_outbox for delete
to authenticated
using (false);

-- 3) Motor: procesa sesiones scheduled cuyo cutoff ya pasó
-- Concurrencia segura: FOR UPDATE SKIP LOCKED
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
    else
      v_new_status := 'cancelled';
    end if;

    -- Update idempotente (solo si sigue scheduled)
    update public.sessions
    set status = v_new_status,
        decided_at = now()
    where id = r.id
      and status = 'scheduled';

    -- Si no actualizó filas, alguien ya la procesó: saltamos outbox
    if not found then
      continue;
    end if;

    -- Enqueue notificación (dedupe por unique index)
    insert into public.notifications_outbox (session_id, event_type, payload)
    values (
      r.id,
      case when v_new_status = 'confirmed' then 'session_confirmed' else 'session_cancelled' end,
      jsonb_build_object(
        'session_id', r.id,
        'new_status', v_new_status,
        'booked', v_booked,
        'capacity', r.capacity,
        'min_required', r.min_required,
        'starts_at', r.starts_at,
        'cutoff_at', r.cutoff_at
      )
    )
    on conflict (session_id, event_type) do nothing;

    v_processed := v_processed + 1;
  end loop;

  return v_processed;
end;
$$;

-- Permitir que usuarios autenticados ejecuten (cron/service role también podrá)
grant execute on function public.process_cutoffs(int) to authenticated;
