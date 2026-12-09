-- =============================================================================
-- Upstage: Rename Speech Profiles -> Speech Presets
-- =============================================================================

do $$
begin
  if to_regclass('public.speech_profiles') is not null
     and to_regclass('public.speech_presets') is null then
    alter table public.speech_profiles rename to speech_presets;
  end if;
end $$;

alter table public.speech_presets
  drop column if exists avatar_ref;

do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'rehearsal_sessions'
      and column_name = 'profile_id'
  ) then
    alter table public.rehearsal_sessions
      rename column profile_id to preset_id;
  end if;
end $$;

do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'user_preferences'
      and column_name = 'active_profile_id'
  ) then
    alter table public.user_preferences
      rename column active_profile_id to active_preset_id;
  end if;
end $$;

alter index if exists public.idx_speech_profiles_user_updated
  rename to idx_speech_presets_user_updated;

alter index if exists public.idx_rehearsal_sessions_user_profile_time
  rename to idx_rehearsal_sessions_user_preset_time;

drop policy if exists "Users manage own speech_profiles" on public.speech_presets;
drop policy if exists "Users manage own speech_presets" on public.speech_presets;
create policy "Users manage own speech_presets"
  on public.speech_presets for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

grant select, insert, update, delete
  on public.speech_presets
  to authenticated;
