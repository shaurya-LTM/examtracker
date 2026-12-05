-- PrepTrack Supabase foundation
-- Run once in Supabase SQL Editor on a NEW project.
-- This creates the data model and baseline RLS. Social invite acceptance,
-- leaderboard views, and public student discovery are intentionally not exposed yet.
create extension if not exists pgcrypto;

do $$ begin
  create type public.progress_status as enum ('not_started','in_progress','completed');
exception when duplicate_object then null; end $$;
do $$ begin
  create type public.friendship_status as enum ('pending','accepted','declined','blocked');
exception when duplicate_object then null; end $$;

create table if not exists public.branches (
  id text primary key, name text not null unique, created_at timestamptz not null default now()
);
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique,
  display_name text,
  branch_id text references public.branches(id),
  semester smallint not null default 1 check (semester between 1 and 8),
  academic_year smallint not null default 1 check (academic_year between 1 and 5),
  leaderboard_visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint username_format check (username is null or username ~ '^[a-zA-Z0-9_]{3,24}$')
);
create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references public.branches(id),
  semester smallint not null check (semester between 1 and 8),
  code text not null, name text not null, source_booklet text,
  created_at timestamptz not null default now(),
  unique(branch_id,semester,code)
);
create table if not exists public.units (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null references public.subjects(id) on delete cascade,
  unit_number smallint not null check(unit_number>0),
  title text not null, unique(subject_id,unit_number)
);
create table if not exists public.topics (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references public.units(id) on delete cascade,
  topic_number smallint not null check(topic_number>0),
  title text not null, unique(unit_id,topic_number)
);
create table if not exists public.topic_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  topic_id uuid not null references public.topics(id) on delete cascade,
  status public.progress_status not null default 'not_started',
  notes text,
  updated_at timestamptz not null default now(),
  primary key(user_id,topic_id)
);
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status public.friendship_status not null default 'pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(requester_id<>addressee_id),
  unique(requester_id,addressee_id)
);
create table if not exists public.circles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check(length(name) between 2 and 60),
  description text,
  is_private boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.circle_members (
  circle_id uuid not null references public.circles(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check(role in ('owner','admin','member')),
  joined_at timestamptz not null default now(),
  primary key(circle_id,user_id)
);
create table if not exists public.circle_invites (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles(id) on delete cascade,
  token_hash text not null unique,
  expires_at timestamptz not null,
  max_uses integer not null default 10 check(max_uses between 1 and 100),
  uses integer not null default 0 check(uses>=0),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);
create table if not exists public.study_activity (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  activity_type text not null check(activity_type in ('topic_completed','topic_reopened','study_session')),
  topic_id uuid references public.topics(id) on delete set null,
  duration_minutes integer check(duration_minutes is null or duration_minutes between 1 and 1440),
  created_at timestamptz not null default now()
);

create index if not exists subjects_branch_semester_idx on public.subjects(branch_id,semester);
create index if not exists topics_unit_idx on public.topics(unit_id);
create index if not exists progress_user_idx on public.topic_progress(user_id,updated_at desc);
create index if not exists activity_user_date_idx on public.study_activity(user_id,created_at desc);
create index if not exists friendships_lookup_idx on public.friendships(requester_id,addressee_id,status);
create index if not exists circle_members_user_idx on public.circle_members(user_id);

create or replace function public.set_updated_at()
returns trigger language plpgsql set search_path=public as $$
begin new.updated_at=now(); return new; end $$;

drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at before update on public.profiles
for each row execute function public.set_updated_at();
drop trigger if exists progress_updated_at on public.topic_progress;
create trigger progress_updated_at before update on public.topic_progress
for each row execute function public.set_updated_at();
drop trigger if exists friendships_updated_at on public.friendships;
create trigger friendships_updated_at before update on public.friendships
for each row execute function public.set_updated_at();

-- Create a profile automatically after successful Supabase Auth signup.
-- Do not hardcode a guessed KIET email format here; verify the actual institutional
-- email domain/pattern with KIET before restricting registration.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.profiles(id,display_name)
  values(new.id,coalesce(new.raw_user_meta_data->>'display_name',''))
  on conflict(id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

alter table public.branches enable row level security;
alter table public.profiles enable row level security;
alter table public.subjects enable row level security;
alter table public.units enable row level security;
alter table public.topics enable row level security;
alter table public.topic_progress enable row level security;
alter table public.friendships enable row level security;
alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.circle_invites enable row level security;
alter table public.study_activity enable row level security;

-- Re-runnable policy setup.
do $$ declare p record; begin
  for p in select schemaname,tablename,policyname from pg_policies
    where schemaname='public' and tablename in
    ('branches','profiles','subjects','units','topics','topic_progress','friendships','circles','circle_members','circle_invites','study_activity')
  loop execute format('drop policy if exists %I on %I.%I',p.policyname,p.schemaname,p.tablename); end loop;
end $$;

create policy branches_read on public.branches for select to authenticated using(true);
create policy subjects_read on public.subjects for select to authenticated using(true);
create policy units_read on public.units for select to authenticated using(true);
create policy topics_read on public.topics for select to authenticated using(true);

create policy profiles_read_self_or_friend on public.profiles for select to authenticated
using (
  id=auth.uid() or (
    leaderboard_visible and exists (
      select 1 from public.friendships f
      where f.status='accepted'
      and ((f.requester_id=auth.uid() and f.addressee_id=id)
        or (f.addressee_id=auth.uid() and f.requester_id=id))
    )
  )
);
create policy profiles_insert_self on public.profiles for insert to authenticated
with check(id=auth.uid());
create policy profiles_update_self on public.profiles for update to authenticated
using(id=auth.uid()) with check(id=auth.uid());

create policy progress_read_own on public.topic_progress for select to authenticated using(user_id=auth.uid());
create policy progress_insert_own on public.topic_progress for insert to authenticated with check(user_id=auth.uid());
create policy progress_update_own on public.topic_progress for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy progress_delete_own on public.topic_progress for delete to authenticated using(user_id=auth.uid());

create policy friendships_read_participant on public.friendships for select to authenticated
using(requester_id=auth.uid() or addressee_id=auth.uid());
create policy friendships_send_request on public.friendships for insert to authenticated
with check(requester_id=auth.uid() and status='pending');
-- Only the recipient can accept/decline a pending request.
create policy friendships_recipient_decision on public.friendships for update to authenticated
using(addressee_id=auth.uid() and status='pending')
with check(addressee_id=auth.uid() and status in ('accepted','declined'));
create policy friendships_requester_cancel on public.friendships for delete to authenticated
using(requester_id=auth.uid() and status='pending');

create policy circles_read on public.circles for select to authenticated
using(not is_private or owner_id=auth.uid() or exists(
  select 1 from public.circle_members m where m.circle_id=circles.id and m.user_id=auth.uid()
));
create policy circles_create_own on public.circles for insert to authenticated with check(owner_id=auth.uid());
create policy circles_update_own on public.circles for update to authenticated using(owner_id=auth.uid()) with check(owner_id=auth.uid());
create policy circles_delete_own on public.circles for delete to authenticated using(owner_id=auth.uid());

-- Membership reads are restricted to the caller's own membership row to avoid
-- recursive RLS. Membership invitations/acceptance should use a validated RPC later.
create policy circle_members_read_self on public.circle_members for select to authenticated using(user_id=auth.uid());
create policy circle_members_owner_add on public.circle_members for insert to authenticated
with check(exists(select 1 from public.circles c where c.id=circle_id and c.owner_id=auth.uid()));
create policy circle_members_leave_or_owner_remove on public.circle_members for delete to authenticated
using(user_id=auth.uid() or exists(select 1 from public.circles c where c.id=circle_id and c.owner_id=auth.uid()));

create policy circle_invites_owner_read on public.circle_invites for select to authenticated using(created_by=auth.uid());
create policy circle_invites_owner_create on public.circle_invites for insert to authenticated
with check(created_by=auth.uid() and exists(select 1 from public.circles c where c.id=circle_id and c.owner_id=auth.uid()));
create policy circle_invites_owner_delete on public.circle_invites for delete to authenticated using(created_by=auth.uid());

create policy activity_read_own on public.study_activity for select to authenticated using(user_id=auth.uid());
create policy activity_insert_own on public.study_activity for insert to authenticated with check(user_id=auth.uid());

-- No client-writable aggregate scores. Leaderboards must be computed from
-- validated progress data in a later view/RPC with explicit privacy rules.


-- Course-level progress used by the current PrepTrack dashboard.
-- This is separate from topic_progress so the frontend can sync its current
-- course checklist without pretending a course checkbox is a full topic syllabus.
create table if not exists public.course_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  branch_id text not null references public.branches(id),
  semester smallint not null default 1 check(semester between 1 and 8),
  course_code text not null,
  completed boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key(user_id,branch_id,semester,course_code)
);
create index if not exists course_progress_user_idx
  on public.course_progress(user_id,updated_at desc);
alter table public.course_progress enable row level security;
drop policy if exists course_progress_read_own on public.course_progress;
drop policy if exists course_progress_insert_own on public.course_progress;
drop policy if exists course_progress_update_own on public.course_progress;
drop policy if exists course_progress_delete_own on public.course_progress;
create policy course_progress_read_own on public.course_progress
  for select to authenticated using(user_id=auth.uid());
create policy course_progress_insert_own on public.course_progress
  for insert to authenticated with check(user_id=auth.uid());
create policy course_progress_update_own on public.course_progress
  for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy course_progress_delete_own on public.course_progress
  for delete to authenticated using(user_id=auth.uid());
