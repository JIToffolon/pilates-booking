-- 0) Asegurar pg_net (para que pg_cron pueda invocar Edge Functions)
create extension if not exists pg_net;

-- 1) Si te faltan columnas (vos ya usás sent_at / last_error en mock), las aseguramos
alter table public.notifications_outbox
  add column if not exists sent_at timestamptz,
  add column if not exists last_error text;

-- 2) (Opcional pero recomendado) permitir delivery_status='sending' si tenés check constraint
do $$
declare
  c_name text := 'notifications_outbox_delivery_status_check';
begin
  if exists (select 1 from pg_constraint where conname = c_name) then
    -- Si existe, la recreamos con sending incluido (ajustá los valores si tu check es distinto)
    execute format('alter table public.notifications_outbox drop constraint %I', c_name);
    execute format($fmt$
      alter table public.notifications_outbox
        add constraint %I
        check (delivery_status in ('pending','sending','sent','failed'))
    $fmt$, c_name);
  end if;
end $$;

-- 3) Claim: pending(twilio) -> sending (con SKIP LOCKED)
create or replace function public.claim_outbox_twilio(p_limit int default 25)
returns setof public.notifications_outbox
language sql
security definer
set search_path = public
as $$
  with cte as (
    select id
    from public.notifications_outbox
    where delivery_status = 'pending'
      and provider = 'twilio'
      and channel = 'whatsapp'
    order by created_at asc
    limit p_limit
    for update skip locked
  )
  update public.notifications_outbox n
  set delivery_status = 'sending',
      attempt_count = n.attempt_count + 1,
      last_error = null
  from cte
  where n.id = cte.id
  returning n.*;
$$;

create or replace function public.mark_outbox_sent(p_id uuid, p_provider_message_id text)
returns void
language sql
security definer
set search_path = public
as $$
  update public.notifications_outbox
  set delivery_status = 'sent',
      provider_message_id = p_provider_message_id,
      sent_at = now(),
      last_error = null
  where id = p_id;
$$;

create or replace function public.mark_outbox_failed(p_id uuid, p_error text)
returns void
language sql
security definer
set search_path = public
as $$
  update public.notifications_outbox
  set delivery_status = 'failed',
      last_error = left(p_error, 1000)
  where id = p_id;
$$;
