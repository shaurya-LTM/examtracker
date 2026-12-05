-- PrepTrack hotfix 003: runtime permission, identifier and pgcrypto fixes.
-- Safe to run repeatedly after migration 002.

-- The table already has participant-only RLS policies. Grant the SQL privilege
-- required for authenticated reads; RLS still restricts rows to participants.
grant select on table public.friendships to authenticated;

-- Resolve pgcrypto from the Supabase extensions schema explicitly.
create or replace function public.create_study_circle(p_name text,p_description text default null)
returns table(circle_id uuid,invite_code text)
language plpgsql security definer set search_path=public,extensions,auth as $$
declare cid uuid; raw_code text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if length(trim(p_name)) not between 2 and 60 then raise exception 'Circle name must be 2–60 characters'; end if;
  raw_code := upper(encode(extensions.gen_random_bytes(6),'hex'));
  insert into public.circles(owner_id,name,description,is_private)
    values(auth.uid(),trim(p_name),left(p_description,500),true) returning id into cid;
  insert into public.circle_members(circle_id,user_id,role) values(cid,auth.uid(),'owner');
  insert into public.circle_invites(circle_id,token_hash,expires_at,max_uses,created_by)
    values(cid,encode(extensions.digest(raw_code,'sha256'),'hex'),now()+interval '7 days',25,auth.uid());
  return query select cid,raw_code;
end $$;

create or replace function public.join_study_circle(p_invite_code text)
returns uuid language plpgsql security definer set search_path=public,extensions,auth as $$
declare cid uuid; invite_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select i.id,i.circle_id into invite_id,cid from public.circle_invites i
  where i.token_hash=encode(extensions.digest(upper(trim(p_invite_code)),'sha256'),'hex')
    and i.expires_at>now() and i.uses<i.max_uses
  for update;
  if invite_id is null then raise exception 'Invite code is invalid, expired or exhausted'; end if;
  insert into public.circle_members(circle_id,user_id,role) values(cid,auth.uid(),'member')
  on conflict(circle_id,user_id) do nothing;
  update public.circle_invites set uses=uses+1 where id=invite_id;
  return cid;
end $$;

create or replace function public.rotate_circle_invite(p_circle_id uuid)
returns text language plpgsql security definer set search_path=public,extensions,auth as $$
declare raw_code text;
begin
  if not exists(select 1 from public.circles c where c.id=p_circle_id and c.owner_id=auth.uid()) then
    raise exception 'Only the circle owner can rotate the invite';
  end if;
  delete from public.circle_invites where circle_id=p_circle_id;
  raw_code := upper(encode(extensions.gen_random_bytes(6),'hex'));
  insert into public.circle_invites(circle_id,token_hash,expires_at,max_uses,created_by)
  values(p_circle_id,encode(extensions.digest(raw_code,'sha256'),'hex'),now()+interval '7 days',25,auth.uid());
  return raw_code;
end $$;

-- Qualify the table column that collided with the function's OUT parameter user_id.
create or replace function public.get_leaderboard(p_scope text,p_circle_id uuid default null)
returns table(rank bigint,user_id uuid,username text,display_name text,branch_id text,progress_percent integer,completed_topics bigint,total_topics bigint)
language plpgsql stable security definer set search_path=public,auth as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_scope not in ('college','branch','friends','circle') then raise exception 'Invalid leaderboard scope'; end if;
  if p_scope='circle' and not exists(
    select 1 from public.circle_members cm_check
    where cm_check.circle_id=p_circle_id and cm_check.user_id=auth.uid()
  ) then raise exception 'Circle membership required'; end if;
  return query
  with eligible as (
    select p.id,p.username,p.display_name,p.branch_id,p.semester
    from public.profiles p
    where p.leaderboard_visible and p.username is not null and (
      p_scope='college'
      or (p_scope='branch' and p.branch_id=(select me.branch_id from public.profiles me where me.id=auth.uid()))
      or (p_scope='friends' and exists(select 1 from public.friendships f where f.status='accepted' and
        ((f.requester_id=auth.uid() and f.addressee_id=p.id) or (f.addressee_id=auth.uid() and f.requester_id=p.id))))
      or (p_scope='circle' and exists(select 1 from public.circle_members cm where cm.circle_id=p_circle_id and cm.user_id=p.id))
    )
  ),
  totals as (
    select s.branch_id,s.semester,count(t.id)::bigint total
    from public.subjects s join public.units u on u.subject_id=s.id join public.topics t on t.unit_id=u.id
    group by s.branch_id,s.semester
  ),
  scores as (
    select e.id,e.username,e.display_name,e.branch_id,coalesce(t.total,0) total,
      count(tp.topic_id) filter(where tp.status='completed')::bigint completed
    from eligible e left join totals t on t.branch_id=e.branch_id and t.semester=e.semester
    left join public.subjects s on s.branch_id=e.branch_id and s.semester=e.semester
    left join public.units u on u.subject_id=s.id
    left join public.topics topic on topic.unit_id=u.id
    left join public.topic_progress tp on tp.topic_id=topic.id and tp.user_id=e.id
    group by e.id,e.username,e.display_name,e.branch_id,t.total
  ),
  ranked as (
    select row_number() over(order by case when total=0 then 0 else completed::numeric/total end desc,completed desc,username) r,
      id,username,display_name,branch_id,
      case when total=0 then 0 else round(100*completed::numeric/total)::integer end pct,
      completed,total from scores
  )
  select r.r,r.id,r.username,r.display_name,r.branch_id,r.pct,r.completed,r.total
  from ranked r order by r.r limit 100;
end $$;

-- Make the intended authenticated RPC grants explicit after replacing functions.
grant execute on function public.create_study_circle(text,text) to authenticated;
grant execute on function public.join_study_circle(text) to authenticated;
grant execute on function public.rotate_circle_invite(uuid) to authenticated;
grant execute on function public.get_leaderboard(text,uuid) to authenticated;
