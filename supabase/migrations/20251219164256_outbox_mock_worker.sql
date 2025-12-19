create or replace function public.process_outbox_mock(p_limit int default 50)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_processed int := 0;
  r record;
begin
  for r in
    select id
    from public.notifications_outbox
    where delivery_status = 'pending'
    order by created_at asc
    limit p_limit
    for update skip locked
  loop
    update public.notifications_outbox
    set delivery_status = 'sent',
        sent_at = now(),
        last_error = null
    where id = r.id
      and delivery_status = 'pending';

    if found then
      v_processed := v_processed + 1;
    end if;
  end loop;

  return v_processed;
end;
$$;

grant execute on function public.process_outbox_mock(int) to authenticated;
