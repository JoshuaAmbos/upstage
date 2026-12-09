-- =============================================================================
-- Upstage: User Profile Avatars (user_preferences.avatar_ref + Storage Bucket)
-- =============================================================================

alter table public.user_preferences
  add column if not exists avatar_ref text;

insert into storage.buckets (id, name, public)
values ('user-avatars', 'user-avatars', false)
on conflict (id) do nothing;

create policy "Users read own avatar objects"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'user-avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "Users upload own avatar objects"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'user-avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "Users update own avatar objects"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'user-avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  )
  with check (
    bucket_id = 'user-avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );

create policy "Users delete own avatar objects"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'user-avatars'
    and auth.uid()::text = (storage.foldername(name))[1]
  );
