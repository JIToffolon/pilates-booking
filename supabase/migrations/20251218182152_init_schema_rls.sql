-- 0) Extensiones
create extension if not exists pgcrypto;

-- 1) Enum / checks (simple con CHECK para roles)
-- (Si preferís enums después los migramos, por ahora check es más flexible)

-- 2) Profiles (1:1 con auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'student' check (role in ('admin', 'student')),
  full_name text,
  phone_e164 text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

-- 3) Trigger: cuando se crea un user en auth.users, crear profile
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, role)
  values (new.id, 'student')
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

-- 4) Helper para RLS: is_admin()
create or replace function public.is_admin()
returns boolean
language sql
stable
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin'
  );
$$;

-- 5) Sessions (clases/sesiones)
create table if not exists public.sessions (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),

  title text not null default 'Pilates',
  starts_at timestamptz not null,
  cutoff_at timestamptz not null,

  capacity int not null check (capacity >= 1),
  min_required int not null check (min_required >= 1),
  status text not null default 'scheduled' check (status in ('scheduled', 'confirmed', 'cancelled')),

  notes text,

  constraint min_required_lte_capacity check (min_required <= capacity)
);

create index if not exists idx_sessions_starts_at on public.sessions (starts_at);
create index if not exists idx_sessions_cutoff_at on public.sessions (cutoff_at);

-- 6) Bookings (reservas)
create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),

  session_id uuid not null references public.sessions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,

  constraint unique_booking_per_user unique (session_id, user_id)
);

create index if not exists idx_bookings_session_id on public.bookings (session_id);
create index if not exists idx_bookings_user_id on public.bookings (user_id);

-- 7) RLS ON
alter table public.profiles enable row level security;
alter table public.sessions enable row level security;
alter table public.bookings enable row level security;

-- 8) Policies: PROFILES
drop policy if exists "profiles_select_own_or_admin" on public.profiles;
create policy "profiles_select_own_or_admin"
on public.profiles for select
to authenticated
using (id = auth.uid() or public.is_admin());

drop policy if exists "profiles_update_own_or_admin" on public.profiles;
create policy "profiles_update_own_or_admin"
on public.profiles for update
to authenticated
using (id = auth.uid() or public.is_admin())
with check (id = auth.uid() or public.is_admin());

-- Nota: insert lo hace el trigger (no exponemos insert a users)
drop policy if exists "profiles_no_insert" on public.profiles;
create policy "profiles_no_insert"
on public.profiles for insert
to authenticated
with check (false);

-- 9) Policies: SESSIONS
drop policy if exists "sessions_select_authenticated" on public.sessions;
create policy "sessions_select_authenticated"
on public.sessions for select
to authenticated
using (true);

drop policy if exists "sessions_admin_insert" on public.sessions;
create policy "sessions_admin_insert"
on public.sessions for insert
to authenticated
with check (public.is_admin());

drop policy if exists "sessions_admin_update" on public.sessions;
create policy "sessions_admin_update"
on public.sessions for update
to authenticated
using (public.is_admin())
with check (public.is_admin());

drop policy if exists "sessions_admin_delete" on public.sessions;
create policy "sessions_admin_delete"
on public.sessions for delete
to authenticated
using (public.is_admin());

-- 10) Policies: BOOKINGS
drop policy if exists "bookings_select_own_or_admin" on public.bookings;
create policy "bookings_select_own_or_admin"
on public.bookings for select
to authenticated
using (user_id = auth.uid() or public.is_admin());

drop policy if exists "bookings_insert_own" on public.bookings;
create policy "bookings_insert_own"
on public.bookings for insert
to authenticated
with check (user_id = auth.uid());

drop policy if exists "bookings_delete_own_or_admin" on public.bookings;
create policy "bookings_delete_own_or_admin"
on public.bookings for delete
to authenticated
using (user_id = auth.uid() or public.is_admin());
