-- =============================================================================
-- Upstage: Per-SpeechProfile Avatar / Visual Cover Reference
-- =============================================================================

alter table public.speech_profiles
  add column if not exists avatar_ref text;
