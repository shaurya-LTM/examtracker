-- PrepTrack migration 006: fix leaderboard output-column ambiguity.
-- In PL/pgSQL, RETURNS TABLE columns are variables. Qualify username in
-- the ranking expression so it resolves to scores.username.
-- Also qualify every selected field in the ranked CTE.

create or replace function public.get_leaderboard(
  p_scope text,
  p_circle_id uuid default null
)
returns table(
  rank bigint,
  user_id uuid,
  username text,
  display_name text,
  branch_id text,
  progress_percent integer,
  completed_topics bigint,
  total_topics bigint
)
language plpgsql
stable
security definer
set search_path=public,auth
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if p_scope not in ('college','branch','friends','circle') then
    raise exception 'Invalid leaderboard scope';
  end if;

  if p_scope='circle' and not exists(
    select 1
    from public.circle_members cm_check
    where cm_check.circle_id=p_circle_id
      and cm_check.user_id=auth.uid()
  ) then
    raise exception 'Circle membership required';
  end if;

  return query
  with eligible as (
    select p.id,p.username,p.display_name,p.branch_id,p.semester
    from public.profiles p
    where p.leaderboard_visible
      and p.username is not null
      and (
        p_scope='college'
        or (
          p_scope='branch'
          and p.branch_id=(
            select me.branch_id
            from public.profiles me
            where me.id=auth.uid()
          )
        )
        or (
          p_scope='friends'
          and exists(
            select 1
            from public.friendships f
            where f.status='accepted'
              and (
                (f.requester_id=auth.uid() and f.addressee_id=p.id)
                or
                (f.addressee_id=auth.uid() and f.requester_id=p.id)
              )
          )
        )
        or (
          p_scope='circle'
          and exists(
            select 1
            from public.circle_members cm
            where cm.circle_id=p_circle_id
              and cm.user_id=p.id
          )
        )
      )
  ),
  totals as (
    select s.branch_id,s.semester,count(t.id)::bigint as total
    from public.subjects s
    join public.units u on u.subject_id=s.id
    join public.topics t on t.unit_id=u.id
    group by s.branch_id,s.semester
  ),
  scores as (
    select
      e.id,
      e.username,
      e.display_name,
      e.branch_id,
      coalesce(t.total,0)::bigint as total,
      count(tp.topic_id) filter(where tp.status='completed')::bigint as completed
    from eligible e
    left join totals t
      on t.branch_id=e.branch_id and t.semester=e.semester
    left join public.subjects s
      on s.branch_id=e.branch_id and s.semester=e.semester
    left join public.units u on u.subject_id=s.id
    left join public.topics topic on topic.unit_id=u.id
    left join public.topic_progress tp
      on tp.topic_id=topic.id and tp.user_id=e.id
    group by e.id,e.username,e.display_name,e.branch_id,t.total
  ),
  ranked as (
    select
      row_number() over(
        order by
          case when scores.total=0 then 0
               else scores.completed::numeric/scores.total end desc,
          scores.completed desc,
          scores.username asc
      ) as position,
      scores.id as student_id,
      scores.username as student_username,
      scores.display_name as student_display_name,
      scores.branch_id as student_branch_id,
      case when scores.total=0 then 0
           else round(100*scores.completed::numeric/scores.total)::integer end as pct,
      scores.completed as completed_count,
      scores.total as total_count
    from scores
  )
  select
    ranked.position,
    ranked.student_id,
    ranked.student_username,
    ranked.student_display_name,
    ranked.student_branch_id,
    ranked.pct,
    ranked.completed_count,
    ranked.total_count
  from ranked
  order by ranked.position
  limit 100;
end;
$$;

revoke all on function public.get_leaderboard(text,uuid) from public,anon;
grant execute on function public.get_leaderboard(text,uuid) to authenticated;
