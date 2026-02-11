-- Supabase schema for Forex Trading Signal Platform

create extension if not exists "uuid-ossp";

create type public.user_role as enum ('trader', 'admin');

create type public.signal_action as enum ('buy', 'sell');

create type public.signal_status as enum ('pending', 'active', 'closed', 'cancelled');

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique,
  full_name text,
  role public.user_role not null default 'trader',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, email)
  values (new.id, new.email)
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;

create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.set_timestamp()
returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

drop trigger if exists set_timestamp_profiles on public.profiles;

create trigger set_timestamp_profiles
before update on public.profiles
for each row execute procedure public.set_timestamp();

alter table public.profiles enable row level security;

create policy "Users can view own profile"
on public.profiles
for select
using (auth.uid() = id);

create policy "Users can update own profile"
on public.profiles
for update
using (auth.uid() = id)
with check (auth.uid() = id);

create table if not exists public.signals (
  id uuid primary key default uuid_generate_v4(),
  created_by uuid not null references public.profiles(id) on delete restrict,
  pair text not null,
  action public.signal_action not null,
  entry_price numeric(18,6) not null,
  stop_loss numeric(18,6) not null,
  take_profit numeric(18,6) not null,
  status public.signal_status not null default 'pending',
  time_posted timestamptz not null default now(),
  time_closed timestamptz,
  notes text,
  timeframe text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_signals_status on public.signals(status);
create index if not exists idx_signals_pair on public.signals(pair);
create index if not exists idx_signals_time_posted on public.signals(time_posted desc);

drop trigger if exists set_timestamp_signals on public.signals;

create trigger set_timestamp_signals
before update on public.signals
for each row execute procedure public.set_timestamp();

alter table public.signals enable row level security;

create or replace function public.is_admin(uid uuid)
returns boolean as $$
  select exists (
    select 1 from public.profiles
    where id = uid and role = 'admin'
  );
$$ language sql stable security definer;

create policy "Authenticated users can read signals"
on public.signals
for select
using (auth.role() = 'authenticated');

create policy "Admins can create signals"
on public.signals
for insert
with check (public.is_admin(auth.uid()));

create policy "Admins can update signals"
on public.signals
for update
using (public.is_admin(auth.uid()))
with check (public.is_admin(auth.uid()));

create policy "Admins can delete signals"
on public.signals
for delete
using (public.is_admin(auth.uid()));

