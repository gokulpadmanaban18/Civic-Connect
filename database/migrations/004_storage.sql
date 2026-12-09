-- Private bucket. Files live at <user_id>/<problem_id>/<file>.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('problem-evidence', 'problem-evidence', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy evidence_upload on storage.objects for insert to authenticated with check (
  bucket_id = 'problem-evidence' and (storage.foldername(name))[1] = auth.uid()::text);

-- A file is readable only if its database row is visible to the caller (RLS applies inside).
create policy evidence_read on storage.objects for select to anon, authenticated using (
  bucket_id = 'problem-evidence' and (
    exists (select 1 from public.problem_images i where i.storage_path = name)
    or exists (select 1 from public.resolution_evidence e where e.storage_path = name)));
