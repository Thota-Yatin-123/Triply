begin;

alter table public.groups
  add column if not exists image_path text;

alter table public.group_invitations
  alter column invited_email drop not null,
  alter column token_hash drop not null,
  add column if not exists invited_user_id uuid
    references auth.users(id) on delete cascade;

create unique index if not exists group_invitations_pending_user_idx
  on public.group_invitations(group_id, invited_user_id)
  where status = 'pending' and invited_user_id is not null;

create or replace function public.search_triply_accounts(p_query text)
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
  if auth.uid() is null then
    raise exception 'Authentication required';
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
  order by
    coalesce(u.raw_user_meta_data ->> 'full_name', ''),
    u.created_at
  limit 12;
end;
$$;

create or replace function public.invite_triply_account(
  p_group_id uuid,
  p_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_invitation_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  perform 1
  from public.groups
  where id = p_group_id
  for update;

  if not public.is_group_admin(p_group_id) then
    raise exception 'Group administrator permission required';
  end if;

  if p_user_id is null or p_user_id = auth.uid() then
    raise exception 'Choose another Triply account';
  end if;

  if not exists (select 1 from auth.users where id = p_user_id) then
    raise exception 'Triply account not found';
  end if;

  if exists (
    select 1 from public.group_members
    where group_id = p_group_id and user_id = p_user_id
  ) then
    raise exception 'This person is already a group member';
  end if;

  insert into public.group_invitations (
    group_id, invited_user_id, invited_by, expires_at
  )
  values (
    p_group_id, p_user_id, auth.uid(), now() + interval '7 days'
  )
  returning id into v_invitation_id;

  return v_invitation_id;
end;
$$;

create or replace function public.accept_triply_group_invitation(
  p_invitation_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_invitation public.group_invitations%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select *
  into v_invitation
  from public.group_invitations
  where id = p_invitation_id
    and invited_user_id = auth.uid()
  for update;

  if not found
    or v_invitation.status <> 'pending'
    or v_invitation.expires_at <= now() then
    raise exception 'Invitation is invalid or expired';
  end if;

  perform 1
  from public.groups
  where id = v_invitation.group_id
  for update;

  insert into public.group_members (
    group_id, user_id, role, invited_by
  )
  values (
    v_invitation.group_id, auth.uid(), 'member', v_invitation.invited_by
  )
  on conflict (group_id, user_id) do nothing;

  update public.group_invitations
  set status = 'accepted'
  where id = v_invitation.id;

  return v_invitation.group_id;
end;
$$;

create or replace function public.list_my_group_invitations()
returns table (
  invitation_id uuid,
  group_id uuid,
  group_name text,
  invited_by_name text,
  expires_at timestamptz,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    gi.id,
    gi.group_id,
    g.name,
    coalesce(
      nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
      'Triply member'
    ),
    gi.expires_at,
    gi.created_at
  from public.group_invitations gi
  join public.groups g on g.id = gi.group_id
  left join auth.users u on u.id = gi.invited_by
  where gi.invited_user_id = auth.uid()
    and gi.status = 'pending'
    and gi.expires_at > now()
  order by gi.created_at desc;
$$;

drop function public.list_group_invitations(uuid);

create function public.list_group_invitations(p_group_id uuid)
returns table (
  invitation_id uuid,
  invited_user_id uuid,
  invited_name text,
  invitation_status text,
  expires_at timestamptz,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not public.is_group_admin(p_group_id) then
    raise exception 'Group administrator permission required';
  end if;

  return query
  select
    gi.id,
    gi.invited_user_id,
    coalesce(
      nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
      'Triply member'
    ),
    gi.status,
    gi.expires_at,
    gi.created_at
  from public.group_invitations gi
  left join auth.users u on u.id = gi.invited_user_id
  where gi.group_id = p_group_id
  order by gi.created_at desc;
end;
$$;

revoke all on function public.search_triply_accounts(text) from public;
revoke all on function public.invite_triply_account(uuid, uuid) from public;
revoke all on function public.accept_triply_group_invitation(uuid) from public;
revoke all on function public.list_my_group_invitations() from public;
revoke all on function public.list_group_invitations(uuid) from public;

grant execute on function public.search_triply_accounts(text) to authenticated;
grant execute on function public.invite_triply_account(uuid, uuid) to authenticated;
grant execute on function public.accept_triply_group_invitation(uuid) to authenticated;
grant execute on function public.list_my_group_invitations() to authenticated;
grant execute on function public.list_group_invitations(uuid) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'group-photos',
  'group-photos',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = 5242880,
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

drop policy if exists "Group members can view group photos" on storage.objects;
create policy "Group members can view group photos"
on storage.objects for select to authenticated
using (
  bucket_id = 'group-photos'
  and public.is_group_member((storage.foldername(name))[1]::uuid)
);

drop policy if exists "Group admins can upload group photos" on storage.objects;
create policy "Group admins can upload group photos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'group-photos'
  and public.is_group_admin((storage.foldername(name))[1]::uuid)
);

drop policy if exists "Group admins can update group photos" on storage.objects;
create policy "Group admins can update group photos"
on storage.objects for update to authenticated
using (
  bucket_id = 'group-photos'
  and public.is_group_admin((storage.foldername(name))[1]::uuid)
)
with check (
  bucket_id = 'group-photos'
  and public.is_group_admin((storage.foldername(name))[1]::uuid)
);

drop policy if exists "Group admins can delete group photos" on storage.objects;
create policy "Group admins can delete group photos"
on storage.objects for delete to authenticated
using (
  bucket_id = 'group-photos'
  and public.is_group_admin((storage.foldername(name))[1]::uuid)
);

commit;
