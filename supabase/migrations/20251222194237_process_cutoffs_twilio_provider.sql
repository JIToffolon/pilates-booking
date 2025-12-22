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
  v_template text;
begin
  for r in
    select s.id, s.title, s.capacity, s.min_required, s.starts_at, s.cutoff_at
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
      v_template := 'session_confirmed';
    else
      v_new_status := 'cancelled';
      v_event_type := 'session_cancelled';
      v_template := 'session_cancelled';
    end if;

    update public.sessions
    set status = v_new_status,
        decided_at = now()
    where id = r.id
      and status = 'scheduled';

    if not found then
      continue;
    end if;

    insert into public.notifications_outbox (
      session_id,
      recipient_user_id,
      recipient_phone_e164,
      event_type,
      provider,
      channel,
      template_name,
      template_vars,
      payload
    )
    select
      r.id,
      b.user_id,
      p.phone_e164,
      v_event_type,
      'twilio' as provider,          -- 👈 acá el cambio
      'whatsapp' as channel,
      v_template as template_name,
      jsonb_build_object(
        'event_type', v_event_type,
        'session_title', r.title,
        'starts_at', r.starts_at,
        'cutoff_at', r.cutoff_at,
        'new_status', v_new_status,
        'booked', v_booked,
        'capacity', r.capacity,
        'min_required', r.min_required,
        'recipient_user_id', b.user_id,
        'recipient_phone_e164', p.phone_e164,
        'recipient_full_name', p.full_name
      ),
      jsonb_build_object(
        'session_id', r.id,
        'event_type', v_event_type,
        'template_name', v_template
      )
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
