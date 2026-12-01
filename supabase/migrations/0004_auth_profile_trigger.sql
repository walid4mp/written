-- KAWN LIBRARY: create the profile and base reader role for every new Auth user.
-- Run after 0001_schema.sql, 0002_rls.sql and 0003_workflow_rpc.sql.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  requested_username text;
  safe_username text;
begin
  requested_username := coalesce(new.raw_user_meta_data->>'username', '');
  safe_username := regexp_replace(lower(requested_username), '[^a-z0-9_]', '', 'g');
  if length(safe_username) < 3 then
    safe_username := 'user_' || substr(replace(new.id::text, '-', ''), 1, 12);
  end if;
  begin
    insert into public.profiles (id, username, display_name)
    values (
      new.id,
      safe_username,
      coalesce(nullif(new.raw_user_meta_data->>'display_name', ''),
               nullif(new.raw_user_meta_data->>'username', ''),
               split_part(coalesce(new.email, ''), '@', 1))
    )
    on conflict (id) do nothing;
  exception when unique_violation then
    insert into public.profiles (id, username, display_name)
    values (
      new.id,
      'user_' || substr(replace(new.id::text, '-', ''), 1, 12),
      coalesce(nullif(new.raw_user_meta_data->>'display_name', ''),
               split_part(coalesce(new.email, ''), '@', 1))
    )
    on conflict (id) do nothing;
  end;

  insert into public.user_roles (user_id, role)
  values (new.id, 'reader')
  on conflict (user_id, role) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_auth_user();

-- Keep the trigger function unavailable to API roles.
revoke all on function public.handle_new_auth_user() from public, anon, authenticated;

-- Backfill existing Auth users created before this trigger was installed.
insert into public.profiles (id, username, display_name)
select
  u.id,
  'user_' || substr(replace(u.id::text, '-', ''), 1, 12),
  coalesce(nullif(u.raw_user_meta_data->>'display_name', ''),
           nullif(u.email, ''))
from auth.users u
on conflict (id) do nothing;

insert into public.user_roles (user_id, role)
select p.id, 'reader'::app_role
from public.profiles p
on conflict (user_id, role) do nothing;

-- A signed-in member may opt into the writer role; privileged roles remain admin-only.
create or replace function public.register_as_writer()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'يجب تسجيل الدخول أولاً';
  end if;
  insert into public.user_roles (user_id, role)
  values (auth.uid(), 'writer')
  on conflict (user_id, role) do nothing;
end;
$$;
revoke all on function public.register_as_writer() from public, anon;
grant execute on function public.register_as_writer() to authenticated;
