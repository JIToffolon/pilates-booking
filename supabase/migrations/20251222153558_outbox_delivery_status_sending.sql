alter table public.notifications_outbox
  drop constraint if exists notifications_outbox_delivery_status_check;

alter table public.notifications_outbox
  add constraint notifications_outbox_delivery_status_check
  check (delivery_status in ('pending','sending','sent','failed'));
