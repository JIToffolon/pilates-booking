-- Asegurar pg_net (si ya está, no pasa nada)
create extension if not exists pg_net;

-- Logs para ver status/response del Edge Function
create table if not exists public.cron_http_logs (
  id bigserial primary key,
  created_at timestamptz not null default now(),
  job_name text not null,
  request_id bigint not null,
  status_code int,
  response_body text
);

-- IMPORTANTE: hay que dropear porque antes era RETURNS void
drop function if exists public.invoke_send_outbox_twilio(text, text);

create function public.invoke_send_outbox_twilio(p_url text, p_bearer text)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request_id bigint;
  v_status int;
  v_body text;
begin
  v_request_id := net.http_post(
    url := p_url,
    headers := jsonb_build_object('Authorization', 'Bearer ' || p_bearer),
    body := '{}'::jsonb
  );

  select
    r.status_code,
    left(r.body::text, 1000)
  into v_status, v_body
  from net.http_collect_response(v_request_id, timeout_milliseconds := 10000) as r;

  insert into public.cron_http_logs(job_name, request_id, status_code, response_body)
  values ('send-outbox-twilio', v_request_id, v_status, v_body);

  if v_status is null then
    raise exception 'No HTTP response collected for request_id %', v_request_id;
  end if;

  if v_status < 200 or v_status >= 300 then
    raise exception 'send-outbox-twilio HTTP %: %', v_status, coalesce(v_body, '');
  end if;

  return v_status;
end;
$$;
