create or replace function public.rescue_outbox_sending(p_older_than interval default interval '5 minutes')
returns int
language sql
security definer
set search_path = public
as $$
  with u as (
    update public.notifications_outbox
    set delivery_status = 'pending',
        last_error = coalesce(last_error, 'rescued: stuck in sending'),
        -- NO bajamos attempt_count; ya contó el intento
        -- provider_message_id queda null
        sent_at = null
    where delivery_status = 'sending'
      and created_at < now() - p_older_than
    returning 1
  )
  select count(*) from u;
$$;

grant execute on function public.rescue_outbox_sending(interval) to authenticated;
