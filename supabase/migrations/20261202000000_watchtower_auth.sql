-- Watchtower account schema.
-- Run this in the Supabase SQL editor for project ggrfaufusmryedokgssu,
-- or with `supabase db push` once the project is linked.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text,
  display_name text,
  avatar_url text,
  bio text,
  avatar_emoji text not null default '🐰',
  avatar_frame text not null default 'none',
  profile_color bigint,
  total_xp integer not null default 0 check (total_xp >= 0),
  genres text[] not null default '{}',
  rhythm text not null default '',
  chapters_read integer not null default 0 check (chapters_read >= 0),
  onboarding_done boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_username_format
    check (username is null or username ~ '^[a-z0-9._]{3,30}$'),
  constraint profiles_display_name_length
    check (display_name is null or char_length(display_name) <= 60),
  constraint profiles_bio_length
    check (bio is null or char_length(bio) <= 300),
  constraint profiles_avatar_emoji_length
    check (char_length(avatar_emoji) <= 8),
  constraint profiles_avatar_frame_length
    check (char_length(avatar_frame) <= 40),
  constraint profiles_rhythm_length
    check (char_length(rhythm) <= 40),
  constraint profiles_genres_limit
    check (cardinality(genres) <= 20)
);

create unique index if not exists profiles_username_unique
  on public.profiles (lower(username))
  where username is not null;

create table if not exists public.user_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  language text not null default 'fr'
    check (language ~ '^[a-z]{2}(-[A-Z]{2})?$'),
  theme text not null default 'system'
    check (theme in ('system', 'light', 'dark')),
  notification_preferences jsonb not null default '{}'::jsonb,
  privacy_preferences jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.account_activity (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  event_type text not null
    check (event_type ~ '^[a-z0-9_]{3,60}$'),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists account_activity_user_created_idx
  on public.account_activity (user_id, created_at desc);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.protect_profile_columns()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
begin
  new.id = old.id;
  new.created_at = old.created_at;
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists user_settings_set_updated_at on public.user_settings;
create trigger user_settings_set_updated_at
  before update on public.user_settings
  for each row execute function public.set_updated_at();

drop trigger if exists profiles_protect_columns on public.profiles;
create trigger profiles_protect_columns
  before update on public.profiles
  for each row execute function public.protect_profile_columns();

-- Creates the private profile and settings rows as soon as Supabase Auth
-- creates the user. Username is left null so a duplicate email prefix can
-- never abort sign-up; the client fills it during onboarding.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, display_name, avatar_url)
  values (
    new.id,
    nullif(
      coalesce(
        new.raw_user_meta_data ->> 'full_name',
        new.raw_user_meta_data ->> 'name',
        new.raw_user_meta_data ->> 'display_name'
      ),
      ''
    ),
    nullif(
      coalesce(
        new.raw_user_meta_data ->> 'avatar_url',
        new.raw_user_meta_data ->> 'picture'
      ),
      ''
    )
  )
  on conflict (id) do nothing;

  insert into public.user_settings (user_id)
  values (new.id)
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.user_settings enable row level security;
alter table public.account_activity enable row level security;

drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own
  on public.profiles for select
  to authenticated
  using ((select auth.uid()) = id);

drop policy if exists profiles_insert_own on public.profiles;
create policy profiles_insert_own
  on public.profiles for insert
  to authenticated
  with check ((select auth.uid()) = id);

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own
  on public.profiles for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

drop policy if exists user_settings_select_own on public.user_settings;
create policy user_settings_select_own
  on public.user_settings for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists user_settings_insert_own on public.user_settings;
create policy user_settings_insert_own
  on public.user_settings for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists user_settings_update_own on public.user_settings;
create policy user_settings_update_own
  on public.user_settings for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists account_activity_select_own on public.account_activity;
create policy account_activity_select_own
  on public.account_activity for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists account_activity_insert_own on public.account_activity;
create policy account_activity_insert_own
  on public.account_activity for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

revoke all on public.profiles from anon, authenticated;
revoke all on public.user_settings from anon, authenticated;
revoke all on public.account_activity from anon, authenticated;

grant select, insert, update on public.profiles to authenticated;
grant select, insert, update on public.user_settings to authenticated;
grant select, insert on public.account_activity to authenticated;
grant usage, select on sequence public.account_activity_id_seq to authenticated;

revoke all on function public.handle_new_user() from public;
revoke all on function public.set_updated_at() from public;
revoke all on function public.protect_profile_columns() from public;
