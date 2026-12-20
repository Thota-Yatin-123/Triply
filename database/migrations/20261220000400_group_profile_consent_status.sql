create or replace function public.get_my_group_profile_sharing(p_group_id uuid)
returns table(field_key text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null
     or not public.is_group_member(p_group_id) then
    raise exception 'Group membership required';
  end if;

  return query
  select s.field_key
  from public.group_member_profile_shares s
  where s.group_id = p_group_id
    and s.member_user_id = auth.uid();
end;
$$;

revoke all on function public.get_my_group_profile_sharing(uuid) from public;
grant execute on function public.get_my_group_profile_sharing(uuid) to authenticated;
