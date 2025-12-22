create or replace function public.fail_exhausted_pending(p_max_attempts int default 5)
returns int
language sql
security definer
set search_path = public
as $$
  with u as (
    update public.notifications_outbox
    set delivery_status = 'failed',
        last_error = coalesce(last_error, 'exhausted attempts'),
        sent_at = null
    where delivery_status = 'pending'
      and provider = 'twilio'
      and channel = 'whatsapp'
      and attempt_count >= p_max_attempts
    returning 1
  )
  select count(*) from u;
$$;
