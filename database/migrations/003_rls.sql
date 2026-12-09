-- Row Level Security. Start from zero privileges, then grant only what is needed.
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;

do $$
declare t record;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table %I enable row level security', t.tablename);
  end loop;
end $$;

-- Reference data: readable by all, managed by admins.
do $$
declare t text;
begin
  foreach t in array array['roles','districts','taluks','localities','problem_categories','departments'] loop
    execute format('grant select on %I to anon, authenticated', t);
    execute format('create policy read_all on %I for select using (true)', t);
  end loop;
  foreach t in array array['problem_categories','departments'] loop
    execute format('grant insert, update on %I to authenticated', t);
    execute format('grant usage on sequence %I to authenticated', t || '_id_seq');
    execute format('create policy admin_insert on %I for insert to authenticated with check (is_admin())', t);
    execute format('create policy admin_update on %I for update to authenticated using (is_admin()) with check (is_admin())', t);
  end loop;
end $$;

-- Profiles: private. Role and department are not updatable columns.
grant select on profiles to authenticated;
grant update (full_name, phone, district_id, preferred_language) on profiles to authenticated;
create policy own_or_admin on profiles for select to authenticated using (id = auth.uid() or is_admin());
create policy update_own on profiles for update to authenticated
  using (id = auth.uid() and is_active) with check (id = auth.uid());

-- Display names only, for comment threads.
create view public_profiles as select id, full_name from profiles;
revoke all on public_profiles from anon, authenticated;
grant select on public_profiles to authenticated;

-- Problems: status, severity and support_count cannot be written directly.
grant select on problems to anon, authenticated;
grant insert (id, reporter_id, category_id, district_id, taluk_id, locality_id, locality_text,
  title, description, notes, latitude, longitude, observed_at) on problems to authenticated;
grant update (title, description, notes) on problems to authenticated;
create policy view_public on problems for select to anon using (is_public_status(status));
create policy view_allowed on problems for select to authenticated using (
  is_public_status(status) or reporter_id = auth.uid() or is_admin() or is_assigned_to_me(id));
create policy citizen_insert on problems for insert to authenticated
  with check (reporter_id = auth.uid() and is_active_user());
create policy reporter_edit on problems for update to authenticated
  using (reporter_id = auth.uid() and is_active_user() and status = 'more_evidence_required')
  with check (reporter_id = auth.uid());

grant select on problem_images to anon, authenticated;
grant insert on problem_images to authenticated;
create policy view_images on problem_images for select using (can_view_problem(problem_id));
create policy reporter_add on problem_images for insert to authenticated with check (
  uploaded_by = auth.uid() and is_active_user()
  and storage_path like auth.uid()::text || '/' || problem_id::text || '/%'
  and exists (select 1 from problems p where p.id = problem_id and p.reporter_id = auth.uid()
              and p.status in ('pending_verification','more_evidence_required')));

-- History and decisions: read only. Written by the workflow functions.
grant select on problem_verifications, problem_status_history, department_assignments to authenticated;
create policy involved on problem_verifications for select to authenticated using (
  is_admin() or exists (select 1 from problems p where p.id = problem_id and p.reporter_id = auth.uid()));
create policy involved on problem_status_history for select to authenticated using (
  is_admin() or is_assigned_to_me(problem_id)
  or exists (select 1 from problems p where p.id = problem_id and p.reporter_id = auth.uid()));
create policy involved on department_assignments for select to authenticated using (
  is_admin() or is_assigned_to_me(problem_id));

-- Department work.
grant select on progress_updates, resolution_evidence to anon, authenticated;
grant insert (problem_id, author_id, body) on progress_updates to authenticated;
grant insert (problem_id, uploaded_by, storage_path, mime_type, size_bytes, caption)
  on resolution_evidence to authenticated;
grant usage on sequence progress_updates_id_seq to authenticated;
create policy view_progress on progress_updates for select using (can_view_problem(problem_id));
create policy view_evidence on resolution_evidence for select using (can_view_problem(problem_id));
create policy dept_progress on progress_updates for insert to authenticated with check (
  author_id = auth.uid() and my_role() = 'department' and is_assigned_to_me(problem_id)
  and exists (select 1 from problems p where p.id = problem_id and p.status = 'in_progress'));
create policy dept_evidence on resolution_evidence for insert to authenticated with check (
  uploaded_by = auth.uid() and my_role() = 'department' and is_assigned_to_me(problem_id)
  and storage_path like auth.uid()::text || '/' || problem_id::text || '/%'
  and exists (select 1 from problems p where p.id = problem_id and p.status = 'in_progress'));

-- Community: only on publicly visible reports.
grant select on comments, solution_suggestions, community_initiatives to anon, authenticated;
grant insert (problem_id, author_id, parent_id, body) on comments to authenticated;
grant update (is_hidden) on comments to authenticated;
create policy view_comments on comments for select
  using (can_view_problem(problem_id) and (not is_hidden or is_admin()));
create policy add_comment on comments for insert to authenticated with check (
  author_id = auth.uid() and is_active_user() and is_public_problem(problem_id)
  and (parent_id is null or exists (select 1 from comments c
       where c.id = parent_id and c.problem_id = comments.problem_id)));
create policy moderate on comments for update to authenticated using (is_admin()) with check (is_admin());

grant insert (comment_id, reporter_id, reason) on comment_reports to authenticated;
grant select on comment_reports to authenticated;
create policy report_abuse on comment_reports for insert to authenticated
  with check (reporter_id = auth.uid() and is_active_user());
create policy view_reports on comment_reports for select to authenticated
  using (reporter_id = auth.uid() or is_admin());

grant select, delete on supports to authenticated;
grant insert (problem_id, user_id) on supports to authenticated;
create policy own_support on supports for select to authenticated using (user_id = auth.uid() or is_admin());
create policy add_support on supports for insert to authenticated
  with check (user_id = auth.uid() and is_active_user() and is_public_problem(problem_id));
create policy remove_support on supports for delete to authenticated
  using (user_id = auth.uid() and is_active_user());

grant insert (problem_id, author_id, body) on solution_suggestions to authenticated;
create policy view_suggestions on solution_suggestions for select using (can_view_problem(problem_id));
create policy add_suggestion on solution_suggestions for insert to authenticated
  with check (author_id = auth.uid() and is_active_user() and is_public_problem(problem_id));

grant insert (problem_id, created_by, title, description, scheduled_at) on community_initiatives to authenticated;
create policy view_initiatives on community_initiatives for select using (can_view_problem(problem_id));
create policy add_initiative on community_initiatives for insert to authenticated with check (
  created_by = auth.uid() and my_role() in ('volunteer','admin') and is_public_problem(problem_id));

grant select, delete on volunteer_participation to authenticated;
grant insert (initiative_id, volunteer_id) on volunteer_participation to authenticated;
create policy view_participation on volunteer_participation for select to authenticated using (true);
create policy join_initiative on volunteer_participation for insert to authenticated
  with check (volunteer_id = auth.uid() and my_role() = 'volunteer');
create policy leave_initiative on volunteer_participation for delete to authenticated
  using (volunteer_id = auth.uid());

grant select on duplicate_report_links to anon, authenticated;
grant insert (problem_id, other_problem_id, link_type, created_by) on duplicate_report_links to authenticated;
grant update (state, reviewed_by) on duplicate_report_links to authenticated;
grant usage on sequence duplicate_report_links_id_seq to authenticated;
create policy view_links on duplicate_report_links for select using (
  is_admin() or (state = 'confirmed' and is_public_problem(problem_id) and is_public_problem(other_problem_id)));
create policy suggest_link on duplicate_report_links for insert to authenticated with check (
  created_by = auth.uid() and is_active_user()
  and can_view_problem(problem_id) and can_view_problem(other_problem_id));
create policy review_link on duplicate_report_links for update to authenticated
  using (is_admin()) with check (is_admin() and reviewed_by = auth.uid());

grant select on notifications to authenticated;
grant update (read_at) on notifications to authenticated;
create policy own_read on notifications for select to authenticated using (user_id = auth.uid());
create policy own_mark on notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Workflow functions need a signed-in user (each also checks the role itself).
revoke execute on function change_problem_status(uuid, problem_status, text, severity_level),
  set_problem_severity(uuid, severity_level), assign_department(uuid, integer),
  admin_set_role(uuid, text, integer) from public, anon;
grant execute on function change_problem_status(uuid, problem_status, text, severity_level),
  set_problem_severity(uuid, severity_level), assign_department(uuid, integer),
  admin_set_role(uuid, text, integer) to authenticated;
