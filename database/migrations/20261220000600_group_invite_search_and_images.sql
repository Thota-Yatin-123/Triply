begin;

drop function if exists public.search_triply_accounts(text);

create function public.search_triply_accounts(
  p_group_id uuid,
  p_query text
)
returns table (
  user_id uuid,
  display_name text,
  avatar_url text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_query text := trim(coalesce(p_query, ''));
begin
  if auth.uid() is null
     or not public.is_group_admin(p_group_id) then
    raise exception 'Group administrator permission required';
  end if;

  if char_length(v_query) < 2 then
    return;
  end if;

  return query
  select
    u.id,
    coalesce(
      nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
      nullif(trim(concat_ws(
        ' ',
        u.raw_user_meta_data ->> 'first_name',
        u.raw_user_meta_data ->> 'last_name'
      )), ''),
      'Triply member'
    ),
    coalesce(
      nullif(u.raw_user_meta_data ->> 'avatar_url', ''),
      nullif(u.raw_user_meta_data ->> 'picture', '')
    )
  from auth.users u
  where u.id <> auth.uid()
    and (
      coalesce(u.raw_user_meta_data ->> 'full_name', '') ilike '%' || v_query || '%'
      or concat_ws(
        ' ',
        u.raw_user_meta_data ->> 'first_name',
        u.raw_user_meta_data ->> 'last_name'
      ) ilike '%' || v_query || '%'
    )
    and not exists (
      select 1 from public.group_members gm
      where gm.group_id = p_group_id and gm.user_id = u.id
    )
    and not exists (
      select 1 from public.group_invitations gi
      where gi.group_id = p_group_id
        and gi.invited_user_id = u.id
        and gi.status = 'pending'
        and gi.expires_at > now()
    )
  order by u.created_at desc
  limit 12;
end;
$$;

create or replace function public.set_group_image_path(
  p_group_id uuid,
  p_image_path text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if not exists (
    select 1 from public.groups
    where id = p_group_id and owner_id = auth.uid()
  ) then
    raise exception 'Only the group owner can change its image';
  end if;

  if p_image_path is not null
     and p_image_path !~ ('^' || p_group_id::text || '/[^/]+$') then
    raise exception 'Invalid group image path';
  end if;

  update public.groups
  set image_path = p_image_path
  where id = p_group_id;
end;
$$;

revoke all on function public.search_triply_accounts(uuid, text) from public;
revoke all on function public.set_group_image_path(uuid, text) from public;

grant execute on function public.search_triply_accounts(uuid, text) to authenticated;
grant execute on function public.set_group_image_path(uuid, text) to authenticated;

drop policy if exists "Group admins can upload group photos" on storage.objects;
drop policy if exists "Group admins can update group photos" on storage.objects;
drop policy if exists "Group admins can delete group photos" on storage.objects;

drop policy if exists "Group owners can upload group photos" on storage.objects;
drop policy if exists "Group owners can update group photos" on storage.objects;
drop policy if exists "Group owners can delete group photos" on storage.objects;

create policy "Group owners can upload group photos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'group-photos'
  and exists (
    select 1 from public.groups g
    where g.id = (storage.foldername(storage.objects.name))[1]::uuid
      and g.owner_id = auth.uid()
  )
);

create policy "Group owners can update group photos"
on storage.objects for update to authenticated
using (
  bucket_id = 'group-photos'
  and exists (
    select 1 from public.groups g
    where g.id = (storage.foldername(storage.objects.name))[1]::uuid
      and g.owner_id = auth.uid()
  )
)
with check (
  bucket_id = 'group-photos'
  and exists (
    select 1 from public.groups g
    where g.id = (storage.foldername(storage.objects.name))[1]::uuid
      and g.owner_id = auth.uid()
  )
);

create policy "Group owners can delete group photos"
on storage.objects for delete to authenticated
using (
  bucket_id = 'group-photos'
  and exists (
    select 1 from public.groups g
    where g.id = (storage.foldername(storage.objects.name))[1]::uuid
      and g.owner_id = auth.uid()
  )
);

commit;
