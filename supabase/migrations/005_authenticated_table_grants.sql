-- PrepTrack migration 005: grant authenticated table privileges.
-- RLS remains enabled and continues to restrict which rows users can access.
-- Safe to run repeatedly.

grant usage on schema public to anon, authenticated;

-- Public syllabus catalogue: readable by signed-in students only.
grant select on table
  public.branches,
  public.subjects,
  public.units,
  public.topics
to authenticated;

-- A student may read and maintain their own profile; row access is still
-- restricted by the profiles_*_self RLS policies and immutable-course trigger.
grant select, insert, update on table public.profiles to authenticated;

-- Private progress reads are row-scoped by progress_read_own.
-- Writes should go through set_topic_progress(), but these grants support
-- legitimate authenticated reads and existing RLS-governed operations.
grant select on table public.topic_progress to authenticated;

-- Existing social workflows call RPCs for friendship/circle mutations.
-- Grant only the direct profile read/update operations used by the UI.
-- No grants are added to friendships, circles, invites or aggregate scores.

