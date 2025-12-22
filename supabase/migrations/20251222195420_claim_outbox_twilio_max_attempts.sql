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
      and attempt_count < 5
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
