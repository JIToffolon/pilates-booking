-- Necesario para llamar Edge Functions desde cron más adelante
create extension if not exists pg_net;

-- Asegurar columnas usadas por el worker
alter table public.notifications_outbox
  add column if not exists sent_at timestamptz,
  add column if not exists last_error text;

-- (Opcional) Si tu check de delivery_status no permite 'sending', podés saltarte esto.
-- Si tenés un check constraint y rompe, avisame y lo ajustamos.
-- alter table public.notifications_outbox drop constraint if exists notifications_outbox_delivery_status_check;
-- alter table public.notifications_outbox add constraint notifications_outbox_delivery_status_check
--   check (delivery_status in ('pending','sending','sent','failed'));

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
