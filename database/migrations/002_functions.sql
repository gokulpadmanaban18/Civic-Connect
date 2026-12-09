-- Helpers, triggers and the only permitted ways to change status, severity, role.

create or replace function my_role() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select r.name from profiles p join roles r on r.id = p.role_id
  where p.id = auth.uid() and p.is_active
$$;

create or replace function is_admin() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(my_role() = 'admin', false)
$$;

create or replace function is_active_user() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select my_role() is not null
$$;

create or replace function is_public_status(s problem_status) returns boolean
language sql immutable as $$ select s in ('verified','in_progress','resolved','closed') $$;

create or replace function is_assigned_to_me(p_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from department_assignments a join profiles p on p.department_id = a.department_id
    where a.problem_id = p_id and a.is_active and p.id = auth.uid() and p.is_active)
$$;

create or replace function can_view_problem(p_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from problems pr where pr.id = p_id and (
      is_public_status(pr.status) or pr.reporter_id = auth.uid()
      or is_admin() or is_assigned_to_me(pr.id)))
$$;

create or replace function is_public_problem(p_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from problems where id = p_id and is_public_status(status))
$$;

-- New accounts: only citizen or volunteer can be self-selected.
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into profiles (id, full_name, role_id)
  values (new.id,
    left(coalesce(nullif(trim(new.raw_user_meta_data->>'full_name'), ''), 'User'), 100),
    case when new.raw_user_meta_data->>'role' = 'volunteer' then 4 else 1 end);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

create or replace function check_problem() returns trigger
language plpgsql set search_path = public, pg_temp as $$
begin
  if new.observed_at > now() + interval '5 minutes' then
    raise exception 'Observed time cannot be in the future';
  end if;
  if new.taluk_id is not null and not exists
     (select 1 from taluks where id = new.taluk_id and district_id = new.district_id) then
    raise exception 'Taluk does not belong to the district';
  end if;
  if new.locality_id is not null and not exists
     (select 1 from localities where id = new.locality_id and district_id = new.district_id
        and (taluk_id is null or taluk_id = new.taluk_id)) then
    raise exception 'Locality does not belong to the selected area';
  end if;
  return new;
end $$;
create trigger check_problem before insert or update of district_id, taluk_id, locality_id, observed_at
  on problems for each row execute function check_problem();

create or replace function limit_images() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform 1 from problems where id = new.problem_id for update;  -- serialise concurrent uploads
  if (select count(*) from problem_images where problem_id = new.problem_id) >= 5 then
    raise exception 'A report can have at most 5 photographs';
  end if;
  return new;
end $$;
create trigger limit_images before insert on problem_images
  for each row execute function limit_images();

create or replace function sync_support_count() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'INSERT' then
    update problems set support_count = support_count + 1 where id = new.problem_id;
  else
    update problems set support_count = support_count - 1 where id = old.problem_id;
  end if;
  return null;
end $$;
create trigger sync_support_count after insert or delete on supports
  for each row execute function sync_support_count();

create or replace function log_new_problem() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into problem_status_history (problem_id, new_status, changed_by)
  values (new.id, new.status, new.reporter_id);
  insert into notifications (user_id, problem_id, message_key, params)
  values (new.reporter_id, new.id, 'report.submitted', jsonb_build_object('title', new.title));
  return null;
end $$;
create trigger log_new_problem after insert on problems
  for each row execute function log_new_problem();

-- Workflow. Every status change goes through here.
create or replace function change_problem_status(
  p_id uuid, p_new problem_status, p_remarks text default null, p_severity severity_level default null
) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  pr problems;
  admin boolean := is_admin();
  assigned boolean := coalesce(my_role() = 'department', false) and is_assigned_to_me(p_id);
  note text := nullif(trim(p_remarks), '');
  allowed boolean;
begin
  if not is_active_user() then raise exception 'Not authorised' using errcode = '42501'; end if;
  select * into pr from problems where id = p_id for update;
  if not found then raise exception 'Not authorised' using errcode = '42501'; end if;

  allowed := case
    when pr.status = 'pending_verification' and p_new in ('verified','rejected','more_evidence_required')
      then admin and pr.reporter_id <> auth.uid()      -- no self-verification
    when pr.status = 'more_evidence_required' and p_new = 'pending_verification'
      then pr.reporter_id = auth.uid()
    when pr.status = 'verified' and p_new = 'rejected' then admin
    when pr.status = 'verified' and p_new = 'in_progress' then assigned
    when pr.status = 'in_progress' and p_new = 'resolved' then assigned
    when pr.status = 'resolved' and p_new in ('closed','in_progress') then admin
    else false
  end;
  if not allowed then
    raise exception 'Status change % -> % is not permitted', pr.status, p_new using errcode = '42501';
  end if;

  if note is null and (p_new in ('rejected','more_evidence_required')
                       or (pr.status = 'resolved' and p_new = 'in_progress')) then
    raise exception 'Remarks are required';
  end if;
  if p_new = 'verified' then
    if p_severity is null then raise exception 'Severity is required to verify'; end if;
    if not exists (select 1 from problem_images where problem_id = p_id) then
      raise exception 'A photograph is required to verify';
    end if;
  end if;
  if p_new = 'resolved' and not exists (
       select 1 from resolution_evidence e where e.problem_id = p_id and e.created_at >
         coalesce((select max(h.created_at) from problem_status_history h
                   where h.problem_id = p_id and h.old_status = 'resolved' and h.new_status = 'in_progress'),
                  '-infinity')) then
    raise exception 'New resolution evidence is required';
  end if;

  update problems set status = p_new,
    severity = case when p_new = 'verified' then p_severity else severity end
  where id = p_id;

  insert into problem_status_history (problem_id, old_status, new_status, changed_by, remarks)
  values (p_id, pr.status, p_new, auth.uid(), note);

  if pr.status in ('pending_verification','resolved') or p_new = 'rejected' then
    insert into problem_verifications (problem_id, verifier_id, decision, severity, remarks)
    values (p_id, auth.uid(), p_new, p_severity, note);
  end if;

  insert into notifications (user_id, problem_id, message_key, params)
  values (pr.reporter_id, p_id, 'status.' || p_new, jsonb_build_object('title', pr.title));
end $$;

create or replace function set_problem_severity(p_id uuid, p_severity severity_level) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not is_admin() then raise exception 'Not authorised' using errcode = '42501'; end if;
  update problems set severity = p_severity where id = p_id;
  insert into problem_status_history (problem_id, old_status, new_status, changed_by, remarks)
  select id, status, status, auth.uid(), 'Severity set to ' || p_severity from problems where id = p_id;
end $$;

create or replace function assign_department(p_id uuid, p_department integer) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare pr problems;
begin
  if not is_admin() then raise exception 'Not authorised' using errcode = '42501'; end if;
  select * into pr from problems where id = p_id for update;
  if not found or pr.status not in ('verified','in_progress') then
    raise exception 'Only verified or in-progress reports can be assigned';
  end if;
  if not exists (select 1 from departments where id = p_department and is_active) then
    raise exception 'Unknown department';
  end if;
  update department_assignments set is_active = false where problem_id = p_id and is_active;
  insert into department_assignments (problem_id, department_id, assigned_by)
  values (p_id, p_department, auth.uid());
  insert into notifications (user_id, problem_id, message_key, params)
  select u.id, p_id, 'department.assigned', jsonb_build_object('title', pr.title)
  from (select pr.reporter_id as id
        union select id from profiles where department_id = p_department and is_active) u;
end $$;

create or replace function notify_progress() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into notifications (user_id, problem_id, message_key, params)
  select reporter_id, id, 'progress.updated', jsonb_build_object('title', title)
  from problems where id = new.problem_id;
  return null;
end $$;
create trigger notify_progress after insert on progress_updates
  for each row execute function notify_progress();

create or replace function admin_set_role(p_user uuid, p_role text, p_department integer default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not is_admin() then raise exception 'Not authorised' using errcode = '42501'; end if;
  if p_user = auth.uid() then raise exception 'You cannot change your own role'; end if;
  update profiles set role_id = (select id from roles where name = p_role),
    department_id = case when p_role = 'department' then p_department end
  where id = p_user;
end $$;

-- Possible duplicates among publicly visible reports only. Nothing is merged or deleted.
create or replace function find_similar_problems(
  p_category integer, p_lat double precision, p_lng double precision, p_radius_m integer default 300
) returns table (id uuid, title text, status problem_status, support_count integer, distance_m integer)
language sql stable security definer set search_path = public, pg_temp as $$
  select * from (
    select pr.id, pr.title, pr.status, pr.support_count,
      (6371000 * 2 * asin(least(1, sqrt(
         power(sin(radians(pr.latitude - p_lat) / 2), 2) +
         cos(radians(p_lat)) * cos(radians(pr.latitude)) *
         power(sin(radians(pr.longitude - p_lng) / 2), 2)))))::integer as distance_m
    from problems pr
    where pr.category_id = p_category and pr.status in ('verified','in_progress','resolved')
      and pr.latitude between p_lat - 0.03 and p_lat + 0.03
      and pr.longitude between p_lng - 0.03 and p_lng + 0.03
  ) s
  where s.distance_m <= least(p_radius_m, 2000)
  order by s.distance_m limit 10
$$;
