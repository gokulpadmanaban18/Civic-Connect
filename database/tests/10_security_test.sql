\set ON_ERROR_STOP on
\o /dev/null
create schema t;
grant usage on schema t to anon, authenticated;
create function t.login(u text) returns void language sql as
  $$ select set_config('request.jwt.claim.sub', u, false) $$;
create function t.ok(cond boolean, label text) returns void language plpgsql as $$
begin if cond is not true then raise exception 'FAIL: %', label; end if; raise notice 'PASS: %', label; end $$;
-- statement must be refused: either an error, or zero rows affected
create function t.denied(q text, label text) returns void language plpgsql as $$
declare n bigint;
begin
  begin execute q; get diagnostics n = row_count;
  exception when others then raise notice 'PASS: %  [%]', label, sqlerrm; return; end;
  if n > 0 then raise exception 'FAIL (was allowed): %', label; end if;
  raise notice 'PASS: %  [0 rows]', label;
end $$;
grant execute on all functions in schema t to anon, authenticated;

\set cit '00000000-0000-0000-0000-000000000001'
\set adm '00000000-0000-0000-0000-000000000002'
\set dep '00000000-0000-0000-0000-000000000003'
\set vol '00000000-0000-0000-0000-000000000004'
\set oth '00000000-0000-0000-0000-000000000005'
\set p '10000000-0000-0000-0000-000000000001'

insert into auth.users values
 (:'cit','{"full_name":"Test Citizen"}'), (:'adm','{"full_name":"Test Admin","role":"admin"}'),
 (:'dep','{"full_name":"Test Officer"}'), (:'vol','{"full_name":"Test Volunteer","role":"volunteer"}'),
 (:'oth','{"full_name":"Other Officer"}');
select t.ok((select role_id from profiles where id = :'adm') = 1, 'signup cannot self-select admin');
select t.ok((select role_id from profiles where id = :'vol') = 4, 'signup can select volunteer');
select t.ok((select count(*) from districts) = 38, '38 districts seeded');
select t.ok((select count(*) from problem_categories) = 10, '10 categories seeded');
insert into departments (name_en) values ('TEST Dept A'), ('TEST Dept B');
update profiles set role_id = 2 where id = :'adm';
update profiles set role_id = 3, department_id = 1 where id = :'dep';
update profiles set role_id = 3, department_id = 2 where id = :'oth';

set role authenticated;
select t.login(:'cit');
insert into problems (id, reporter_id, category_id, district_id, locality_text, title, description, latitude, longitude, observed_at)
values (:'p', :'cit', 1, 3, 'Test street', 'Test pothole report', 'A test description long enough to pass.', 13.0827, 80.2707, now());
select t.denied(format('insert into problems (reporter_id, category_id, district_id, locality_text, title, description, latitude, longitude, observed_at) values (%L,1,3,''x street'',''Outside state'',''A test description long enough to pass.'',28.6,77.2,now())', :'cit'), 'coordinates outside Tamil Nadu rejected');
select t.denied(format('insert into problems (reporter_id, category_id, district_id, locality_text, title, description, latitude, longitude, observed_at) values (%L,1,3,''x street'',''Forged reporter'',''A test description long enough to pass.'',13,80,now())', :'adm'), 'cannot report as someone else');
select t.denied('update problems set status = ''verified''', 'citizen cannot write status');
select t.denied('update profiles set role_id = 2', 'citizen cannot promote self');
select t.denied(format('select change_problem_status(%L,''verified'',null,''high'')', :'p'), 'citizen cannot verify');
select t.denied(format('insert into supports (problem_id) values (%L)', :'p'), 'cannot support an unverified report');

reset role; set role anon; select t.login('');
select t.ok((select count(*) from problems) = 0, 'public cannot see pending report');
select t.denied('select * from profiles', 'public cannot read profiles');
select t.denied(format('select change_problem_status(%L,''verified'')', :'p'), 'public cannot call workflow');

reset role; set role authenticated; select t.login(:'adm');
select t.denied(format('select change_problem_status(%L,''verified'',null,''high'')', :'p'), 'cannot verify without a photo');
select t.login(:'cit');
insert into problem_images (problem_id, uploaded_by, storage_path, mime_type, size_bytes)
values (:'p', :'cit', :'cit' || '/' || :'p' || '/a.jpg', 'image/jpeg', 1000);
insert into storage.objects (bucket_id, name) values ('problem-evidence', :'cit' || '/' || :'p' || '/a.jpg');
select t.denied(format('insert into storage.objects (bucket_id,name) values (''problem-evidence'',%L)', :'adm' || '/x/y.jpg'), 'cannot upload into another user folder');
select t.denied(format('insert into problem_images (problem_id,uploaded_by,storage_path,mime_type,size_bytes) values (%L,%L,%L,''application/pdf'',10)', :'p', :'cit', :'cit' || '/' || :'p' || '/b.pdf'), 'non-image rejected');

reset role; set role anon; select t.login('');
select t.ok((select count(*) from storage.objects) = 0, 'public cannot read pending photo');

reset role; set role authenticated; select t.login(:'adm');
select t.denied(format('select change_problem_status(%L,''rejected'')', :'p'), 'rejection needs remarks');
select change_problem_status(:'p', 'more_evidence_required', 'Please add a wider photo');
select t.login(:'cit');
select change_problem_status(:'p', 'pending_verification');
select t.login(:'adm');
select change_problem_status(:'p', 'verified', null, 'medium');
select assign_department(:'p', 1);

reset role; set role anon; select t.login('');
select t.ok((select count(*) from problems) = 1, 'public sees verified report');
select t.ok((select count(*) from storage.objects) = 1, 'public can read verified photo');
select t.ok((select count(*) from find_similar_problems(1, 13.0828, 80.2708)) = 1, 'nearby duplicate found');
select t.ok((select count(*) from find_similar_problems(1, 13.2, 80.2708)) = 0, 'distant report not matched');

reset role; set role authenticated;
select t.login(:'vol');
insert into supports (problem_id) values (:'p');
select t.denied(format('insert into supports (problem_id) values (%L)', :'p'), 'duplicate support vote rejected');
select t.ok((select support_count from problems where id = :'p') = 1, 'support count is 1');
insert into comments (problem_id, body) values (:'p', 'Test comment');
insert into community_initiatives (problem_id, title, description) values (:'p', 'Test initiative', 'test');
insert into volunteer_participation (initiative_id) select id from community_initiatives;
select t.ok((select count(*) from volunteer_participation) = 1, 'volunteer joins initiative');

select t.login(:'oth');
select t.denied(format('select change_problem_status(%L,''in_progress'')', :'p'), 'unassigned department cannot update');
select t.denied(format('insert into progress_updates (problem_id, body) values (%L,''intruding'')', :'p'), 'unassigned department cannot add progress');

select t.login(:'dep');
select change_problem_status(:'p', 'in_progress');
insert into progress_updates (problem_id, body) values (:'p', 'Crew scheduled');
select t.denied(format('select change_problem_status(%L,''resolved'')', :'p'), 'resolve needs evidence');
insert into resolution_evidence (problem_id, storage_path, mime_type, size_bytes)
values (:'p', :'dep' || '/' || :'p' || '/after.jpg', 'image/jpeg', 1000);
select change_problem_status(:'p', 'resolved');
select t.denied(format('select change_problem_status(%L,''closed'')', :'p'), 'department cannot close own work');

select t.login(:'adm');
select change_problem_status(:'p', 'in_progress', 'Repair incomplete');
select t.login(:'dep');
select t.denied(format('select change_problem_status(%L,''resolved'')', :'p'), 'old evidence not reusable after reopening');
insert into resolution_evidence (problem_id, storage_path, mime_type, size_bytes)
values (:'p', :'dep' || '/' || :'p' || '/after2.jpg', 'image/jpeg', 1000);
select change_problem_status(:'p', 'resolved');
select t.login(:'adm');
select change_problem_status(:'p', 'closed');
select t.denied('delete from problem_status_history', 'history cannot be deleted, even by admin');

select t.login(:'cit');
select t.ok((select status from problems where id = :'p') = 'closed', 'full workflow reaches closed');
select t.ok((select count(*) from notifications) >= 8, 'reporter received notifications');
select t.login(:'vol');
select t.ok((select count(*) from notifications) = 0, 'cannot read others notifications');

select t.denied(format('select admin_set_role(%L,''admin'')', :'vol'), 'non-admin cannot change roles');
select t.denied(format('select set_problem_severity(%L,''low'')', :'p'), 'non-admin cannot change severity');
select t.login(:'adm');
select set_problem_severity(:'p', 'high');
select t.ok((select severity from problems where id = :'p') = 'high', 'admin changes severity');
select admin_set_role(:'cit', 'volunteer');
select t.ok((select role_id from profiles where id = :'cit') = 4, 'admin changes role');
select admin_set_active(:'vol', false);
select t.login(:'vol');
select t.denied(format('insert into comments (problem_id, body) values (%L,''again'')', :'p'), 'deactivated user cannot comment');
