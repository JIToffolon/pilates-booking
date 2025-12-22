-- 1) Campos para proveedor y templates
alter table public.notifications_outbox
  add column if not exists provider text not null default 'mock',
  add column if not exists channel text not null default 'whatsapp',
  add column if not exists template_name text,
  add column if not exists template_vars jsonb not null default '{}'::jsonb,
  add column if not exists provider_message_id text,
  add column if not exists attempt_count int not null default 0;

-- Checks (simples, ampliables)
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'notifications_outbox_provider_check'
  ) then
    alter table public.notifications_outbox
      add constraint notifications_outbox_provider_check
      check (provider in ('mock','twilio'));
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'notifications_outbox_channel_check'
  ) then
    alter table public.notifications_outbox
      add constraint notifications_outbox_channel_check
      check (channel in ('whatsapp'));
  end if;
end $$;

create index if not exists idx_outbox_pending_provider
on public.notifications_outbox (delivery_status, provider, created_at);

-- 2) Actualizamos process_cutoffs() para encolar template_name + template_vars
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

    -- Fan-out: 1 notif por booking/destinatario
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
      r.id as session_id,
      b.user_id as recipient_user_id,
      p.phone_e164 as recipient_phone_e164,
      v_event_type as event_type,
      'mock' as provider,              -- mañana lo cambiaremos a 'twilio'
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
      ) as template_vars,
      jsonb_build_object(
        'session_id', r.id,
        'event_type', v_event_type,
        'template_name', v_template,
        'template_vars', jsonb_build_object(
          'session_title', r.title,
          'starts_at', r.starts_at,
          'new_status', v_new_status,
          'recipient_full_name', p.full_name
        )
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

-- 3) Ajuste clave: mock worker SOLO procesa provider='mock'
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
      and provider = 'mock'
    order by created_at asc
    limit p_limit
    for update skip locked
  loop
    update public.notifications_outbox
    set delivery_status = 'sent',
        sent_at = now(),
        attempt_count = attempt_count + 1,
        last_error = null,
        provider_message_id = coalesce(provider_message_id, 'mock:' || id::text)
    where id = r.id
      and delivery_status = 'pending'
      and provider = 'mock';

    if found then
      v_processed := v_processed + 1;
    end if;
  end loop;

  return v_processed;
end;
$$;

grant execute on function public.process_outbox_mock(int) to authenticated;
