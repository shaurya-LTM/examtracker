-- PrepTrack migration 004: persist one-time academic identity during signup.
-- Run after migrations 002 and 003. Safe to run repeatedly.

insert into public.branches(id,name) values
('AMIA','Applied Mathematics and Intelligent Automation'),
('CS','Computer Science'),
('CSE','Computer Science and Engineering'),
('CSE-AI-AIML','Computer Science and Engineering (AI/AIML)'),
('CSE-CS','Computer Science and Engineering (Cyber Security)'),
('CSE-DS','Computer Science and Engineering (Data Science)'),
('CSIT','Computer Science and Information Technology'),
('ECE','Electronics and Communication Engineering'),
('ECE-VLSI','Electronics and Communication Engineering (VLSI)'),
('EEE','Electrical and Electronics Engineering'),
('ELCE','Electronics and Computer Engineering'),
('IT','Information Technology'),
('ME','Mechanical Engineering')
on conflict(id) do update set name=excluded.name;

-- Signup metadata is captured even when email confirmation means there is no
-- browser session immediately after signUp().
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path=public,auth
as $$
declare
  chosen_branch text;
  chosen_semester smallint;
begin
  chosen_branch := nullif(new.raw_user_meta_data->>'branch_id','');
  if chosen_branch is not null and not exists(
    select 1 from public.branches b where b.id=chosen_branch
  ) then
    chosen_branch := null;
  end if;

  chosen_semester := case
    when coalesce(new.raw_user_meta_data->>'semester','') ~ '^[1-8]$'
      then (new.raw_user_meta_data->>'semester')::smallint
    else 1
  end;

  insert into public.profiles(
    id,username,display_name,branch_id,semester,academic_year
  ) values (
    new.id,
    nullif(trim(new.raw_user_meta_data->>'username'),''),
    nullif(trim(new.raw_user_meta_data->>'display_name'),''),
    chosen_branch,
    chosen_semester,
    case when chosen_semester in (1,2) then 1
         when chosen_semester in (3,4) then 2
         when chosen_semester in (5,6) then 3
         else 4 end
  )
  on conflict(id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- Enrolled branch and semester are account identity, not course-browser filters.
-- Once assigned, they cannot be changed through ordinary profile updates.
create or replace function public.keep_enrolled_course_fixed()
returns trigger
language plpgsql
set search_path=public
as $$
begin
  if old.branch_id is not null and new.branch_id is distinct from old.branch_id then
    raise exception 'Your enrolled branch is fixed to your account. Course browsing does not change it.';
  end if;
  if old.branch_id is not null and new.semester is distinct from old.semester then
    raise exception 'Your enrolled semester is fixed to your account. Course browsing does not change it.';
  end if;
  return new;
end $$;

drop trigger if exists profiles_enrolled_course_fixed on public.profiles;
create trigger profiles_enrolled_course_fixed
before update on public.profiles
for each row execute function public.keep_enrolled_course_fixed();

