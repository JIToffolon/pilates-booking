create table if not exists public.cron_http_logs (
  id bigserial primary key,
  created_at timestamptz not null default now(),
  job_name text not null,
  request_id bigint not null,
  status_code int,
  response_body text
);
