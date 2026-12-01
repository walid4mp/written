-- Keep committee_members synchronized with the privileged role table.
-- Without this, granting the committee role alone would not satisfy is_committee().
create or replace function admin_set_role(p_user uuid, p_role app_role, p_grant boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not is_admin() then
    raise exception 'للمدير فقط';
  end if;

  if p_grant then
    insert into user_roles (user_id, role, granted_by)
    values (p_user, p_role, auth.uid())
    on conflict (user_id, role) do nothing;

    if p_role = 'committee' then
      insert into committee_members (user_id, is_active)
      values (p_user, true)
      on conflict (user_id) do update set is_active = true;
    end if;
  else
    delete from user_roles where user_id = p_user and role = p_role;
    if p_role = 'committee' then
      update committee_members set is_active = false where user_id = p_user;
    end if;
  end if;

  insert into admin_audit_log (admin_id, action, target_type, target_id, details)
  values (
    auth.uid(),
    'set_role',
    'user',
    p_user::text,
    jsonb_build_object('role', p_role, 'grant', p_grant)
  );
end;
$$;

grant execute on function admin_set_role(uuid, app_role, boolean) to authenticated;
