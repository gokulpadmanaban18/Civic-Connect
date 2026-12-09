-- Admins can deactivate or reactivate accounts (never their own).
create or replace function admin_set_active(p_user uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not is_admin() then raise exception 'Not authorised' using errcode = '42501'; end if;
  if p_user = auth.uid() then raise exception 'You cannot change your own account status'; end if;
  update profiles set is_active = p_active where id = p_user;
end $$;
revoke execute on function admin_set_active(uuid, boolean) from public, anon;
grant execute on function admin_set_active(uuid, boolean) to authenticated;
