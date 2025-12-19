create extension if not exists pg_cron;

do $$
declare
  v_jobid int;
begin
  -- Job 1: process_cutoffs
  select jobid into v_jobid
  from cron.job
  where jobname = 'process_cutoffs_every_min';

  if v_jobid is not null then
    perform cron.unschedule(v_jobid);
  end if;

  perform cron.schedule(
    'process_cutoffs_every_min',
    '* * * * *',
    $cmd$select public.process_cutoffs(50);$cmd$
  );

  -- Job 2: process_outbox_mock
  select jobid into v_jobid
  from cron.job
  where jobname = 'process_outbox_mock_every_min';

  if v_jobid is not null then
    perform cron.unschedule(v_jobid);
  end if;

  perform cron.schedule(
    'process_outbox_mock_every_min',
    '* * * * *',
    $cmd$select public.process_outbox_mock(50);$cmd$
  );
end $$;
