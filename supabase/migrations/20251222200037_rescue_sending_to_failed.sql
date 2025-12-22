create or replace function public.rescue_outbox_sending_to_failed(p_older_than interval default interval '10 minutes')
returns int
language sql
security definer
set search_path = public
as $$
  with u as (
    update public.notifications_outbox
    set delivery_status = 'failed',
        last_error = coalesce(last_error, 'rescued: stuck in sending'),
        sent_at = null
    where delivery_status = 'sending'
      and created_at < now() - p_older_than
    returning 1
  )
  select count(*) from u;
$$;
