-- =============================================================================
-- Upstage: Initial Supabase Postgres Schema + Row Level Security (RLS)
-- =============================================================================

-- 1. Speech Profiles
create table if not exists public.speech_profiles (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  title text not null,
  min_wpm integer not null,
  max_wpm integer not null,
  rush_threshold integer not null,
  target_duration_seconds integer not null,
  is_active boolean not null default false,
  created_at bigint not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (user_id, id)
);

create index if not exists idx_speech_profiles_user_updated
  on public.speech_profiles(user_id, updated_at desc);

-- 2. Rehearsal Sessions
create table if not exists public.rehearsal_sessions (
  user_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  profile_id text not null,
  start_timestamp bigint not null,
  actual_duration_seconds integer not null,
  total_words integer not null,
  average_wpm double precision not null,
  pause_count integer not null,
  pace_consistency_score double precision not null,
  reflection_notes text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (user_id, id),
  foreign key (user_id, profile_id)
    references public.speech_profiles(user_id, id)
    on delete cascade
);

create index if not exists idx_rehearsal_sessions_user_profile_time
  on public.rehearsal_sessions(user_id, profile_id, start_timestamp desc);

create index if not exists idx_rehearsal_sessions_user_updated
  on public.rehearsal_sessions(user_id, updated_at desc);

-- 3. Telemetry Points
create table if not exists public.telemetry_points (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id text not null,
  second_offset integer not null,
  instant_wpm double precision not null,
  is_pause_event boolean not null default false,
  foreign key (user_id, session_id)
    references public.rehearsal_sessions(user_id, id)
    on delete cascade
);

create index if not exists idx_telemetry_points_user_session
  on public.telemetry_points(user_id, session_id, second_offset asc);

-- 4. User Preferences
create table if not exists public.user_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  speaker_name text,
  theme_mode text not null default 'system',
  dark_stage_hud_mode boolean not null default false,
  active_profile_id text,
  updated_at timestamptz not null default now()
);

-- =============================================================================
-- Row Level Security (RLS)
-- =============================================================================
alter table public.speech_profiles enable row level security;
alter table public.rehearsal_sessions enable row level security;
alter table public.telemetry_points enable row level security;
alter table public.user_preferences enable row level security;

create policy "Users manage own speech_profiles"
  on public.speech_profiles for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users manage own rehearsal_sessions"
  on public.rehearsal_sessions for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users manage own telemetry_points"
  on public.telemetry_points for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create policy "Users manage own user_preferences"
  on public.user_preferences for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- =============================================================================
-- Table Grants for Supabase API roles
-- =============================================================================
grant usage on schema public to anon, authenticated;

grant select, insert, update, delete
  on public.speech_profiles,
     public.rehearsal_sessions,
     public.telemetry_points,
     public.user_preferences
  to authenticated;
