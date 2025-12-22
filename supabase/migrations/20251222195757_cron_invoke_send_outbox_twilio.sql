create extension if not exists pg_net;

create or replace function public.invoke_send_outbox_twilio(p_url text, p_bearer text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform net.http_post(
    url := p_url,
    headers := jsonb_build_object('Authorization', 'Bearer ' || p_bearer),
    body := '{}'::jsonb
  );
end;
$$;
