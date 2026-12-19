begin;

-- ---------------------------------------------------------------------
-- Groups
-- ---------------------------------------------------------------------

create table public.groups (
    id uuid primary key default gen_random_uuid(),
    name text not null check (char_length(trim(name)) between 1 and 80),
    description text check (
        description is null or char_length(description) <= 500
    ),
    created_by uuid references auth.users(id) on delete set null,
    owner_id uuid not null references auth.users(id) on delete cascade,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create table public.group_members (
    group_id uuid not null references public.groups(id) on delete cascade,
    user_id uuid not null references auth.users(id) on delete cascade,
    role text not null default 'member'
        check (role in ('owner', 'admin', 'member')),
    invited_by uuid references auth.users(id) on delete set null,
    joined_at timestamptz not null default now(),
    primary key (group_id, user_id)
);

create index group_members_user_id_idx
    on public.group_members(user_id);

create table public.group_invitations (
    id uuid primary key default gen_random_uuid(),
    group_id uuid not null references public.groups(id) on delete cascade,
    invited_email text not null,
    invited_by uuid references auth.users(id) on delete set null,
    token_hash text not null unique
        check (token_hash ~ '^[0-9a-f]{64}$'),
    status text not null default 'pending'
        check (status in ('pending', 'accepted', 'revoked')),
    expires_at timestamptz not null,
    created_at timestamptz not null default now()
);

create index group_invitations_group_id_idx
    on public.group_invitations(group_id);

create unique index group_invitations_pending_email_idx
    on public.group_invitations(group_id, invited_email)
    where status = 'pending';

-- ---------------------------------------------------------------------
-- RLS helper functions
-- SECURITY DEFINER avoids recursive RLS evaluation.
-- Fixed search_path and fully qualified table names are intentional.
-- ---------------------------------------------------------------------

create or replace function public.is_group_member(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.group_members gm
        where gm.group_id = p_group_id
          and gm.user_id = auth.uid()
    );
$$;

create or replace function public.is_group_admin(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select exists (
        select 1
        from public.group_members gm
        where gm.group_id = p_group_id
          and gm.user_id = auth.uid()
          and gm.role in ('owner', 'admin')
    );
$$;

revoke all on function public.is_group_member(uuid) from public;
revoke all on function public.is_group_admin(uuid) from public;

grant execute on function public.is_group_member(uuid) to authenticated;
grant execute on function public.is_group_admin(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Create a group and its owner membership atomically.
-- ---------------------------------------------------------------------

create or replace function public.create_group(
    p_name text,
    p_description text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_group_id uuid;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    if p_name is null or char_length(trim(p_name)) not between 1 and 80 then
        raise exception 'Group name must contain 1 to 80 characters';
    end if;

    if p_description is not null and char_length(p_description) > 500 then
        raise exception 'Description cannot exceed 500 characters';
    end if;

    insert into public.groups (name, description, created_by, owner_id)
    values (trim(p_name), p_description, v_user_id, v_user_id)
    returning id into v_group_id;

    insert into public.group_members (group_id, user_id, role)
    values (v_group_id, v_user_id, 'owner');

    return v_group_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Invite by email. The client supplies a SHA-256 hex digest of a
-- cryptographically random invitation token, never the raw token.
-- ---------------------------------------------------------------------

create or replace function public.invite_group_member(
    p_group_id uuid,
    p_email text,
    p_token_hash text,
    p_expires_at timestamptz
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_invitation_id uuid;
    v_email text := lower(trim(p_email));
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    perform 1 from public.groups
    where id = p_group_id
    for update;

    if not public.is_group_admin(p_group_id) then
        raise exception 'Group administrator permission required';
    end if;

    if v_email is null or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
        raise exception 'A valid email address is required';
    end if;

    if p_token_hash is null or p_token_hash !~ '^[0-9a-f]{64}$' then
        raise exception 'Invalid invitation token hash';
    end if;

    if p_expires_at <= now()
       or p_expires_at > now() + interval '30 days' then
        raise exception 'Invitation expiry must be within the next 30 days';
    end if;

    if exists (
        select 1
        from public.group_members gm
        join auth.users u on u.id = gm.user_id
        where gm.group_id = p_group_id
          and lower(u.email) = v_email
    ) then
        raise exception 'This person is already a group member';
    end if;

    insert into public.group_invitations (
        group_id, invited_email, invited_by, token_hash, expires_at
    )
    values (
        p_group_id, v_email, v_user_id, p_token_hash, p_expires_at
    )
    returning id into v_invitation_id;

    return v_invitation_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Accept an invitation. The authenticated account email must match.
-- The raw token is never stored in the database.
-- ---------------------------------------------------------------------

create or replace function public.accept_group_invitation(
    p_token_hash text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_user_id uuid := auth.uid();
    v_email text;
    v_email_confirmed_at timestamptz;
    v_invitation public.group_invitations%rowtype;
begin
    if v_user_id is null then
        raise exception 'Authentication required';
    end if;

    if p_token_hash is null or p_token_hash !~ '^[0-9a-f]{64}$' then
        raise exception 'Invalid invitation token';
    end if;

    select lower(u.email), u.email_confirmed_at
    into v_email, v_email_confirmed_at
    from auth.users u
    where u.id = v_user_id;

    select gi.group_id
    into v_invitation.group_id
    from public.group_invitations gi
    where gi.token_hash = p_token_hash;

    if not found then
        raise exception 'Invitation is invalid, expired, or does not match this account';
    end if;

    perform 1 from public.groups
    where id = v_invitation.group_id
    for update;

    select *
    into v_invitation
    from public.group_invitations gi
    where gi.token_hash = p_token_hash
    for update;

    if not found
       or v_invitation.status <> 'pending'
       or v_invitation.expires_at <= now()
       or v_email is null
       or v_email_confirmed_at is null
       or v_invitation.invited_email is distinct from v_email then
        raise exception 'Invitation is invalid, expired, or does not match this account';
    end if;

    insert into public.group_members (
        group_id, user_id, role, invited_by
    )
    values (
        v_invitation.group_id, v_user_id, 'member', v_invitation.invited_by
    )
    on conflict (group_id, user_id) do nothing;

    update public.group_invitations
    set status = 'accepted'
    where id = v_invitation.id;

    return v_invitation.group_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Revoke a pending invitation. Only group admins can do this.
-- ---------------------------------------------------------------------

create or replace function public.revoke_group_invitation(
    p_invitation_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_group_id uuid;
begin
    select gi.group_id
    into v_group_id
    from public.group_invitations gi
    where gi.id = p_invitation_id;

    if v_group_id is null then
        raise exception 'Invitation not found or permission denied';
    end if;

    perform 1 from public.groups
    where id = v_group_id
    for update;

    if not public.is_group_admin(v_group_id) then
        raise exception 'Invitation not found or permission denied';
    end if;

    update public.group_invitations
    set status = 'revoked'
    where id = p_invitation_id
      and status = 'pending';
end;
$$;

-- ---------------------------------------------------------------------
-- Remove a member or leave a group.
-- Owners cannot leave until ownership is transferred.
-- Admins cannot remove owners or other admins.
-- ---------------------------------------------------------------------

create or replace function public.remove_group_member(
    p_group_id uuid,
    p_user_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_actor uuid := auth.uid();
    v_target_role text;
    v_owner_id uuid;
    v_actor_role text;
begin
    if v_actor is null then
        raise exception 'Authentication required';
    end if;

    select g.owner_id
    into v_owner_id
    from public.groups g
    where g.id = p_group_id
    for update;

    if v_owner_id is null then
        raise exception 'Group not found';
    end if;

    select gm.role
    into v_target_role
    from public.group_members gm
    where gm.group_id = p_group_id
      and gm.user_id = p_user_id;

    if v_target_role is null then
        raise exception 'Member not found';
    end if;

    if p_user_id = v_owner_id then
        raise exception 'Transfer ownership before removing the owner';
    end if;

    if v_actor = p_user_id then
        delete from public.group_members
        where group_id = p_group_id and user_id = p_user_id;
        return;
    end if;

    select gm.role
    into v_actor_role
    from public.group_members gm
    where gm.group_id = p_group_id
      and gm.user_id = v_actor;

    if v_actor = v_owner_id then
        null;
    elsif v_actor_role = 'admin' and v_target_role = 'member' then
        null;
    else
        raise exception 'Permission denied';
    end if;

    delete from public.group_members
    where group_id = p_group_id and user_id = p_user_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Only the owner can appoint or demote administrators.
-- ---------------------------------------------------------------------

create or replace function public.set_group_admin(
    p_group_id uuid,
    p_user_id uuid,
    p_make_admin boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_owner_id uuid;
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;

    select g.owner_id
    into v_owner_id
    from public.groups g
    where g.id = p_group_id
    for update;

    if v_owner_id is null or v_owner_id <> auth.uid() then
        raise exception 'Only the group owner can manage administrators';
    end if;

    if p_user_id = v_owner_id then
        raise exception 'The owner role cannot be changed';
    end if;

    update public.group_members
    set role = case when p_make_admin then 'admin' else 'member' end
    where group_id = p_group_id
      and user_id = p_user_id;

    if not found then
        raise exception 'Member not found';
    end if;
end;
$$;

-- ---------------------------------------------------------------------
-- Transfer ownership. The previous owner becomes an administrator.
-- ---------------------------------------------------------------------

create or replace function public.transfer_group_ownership(
    p_group_id uuid,
    p_new_owner_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_owner_id uuid;
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;

    select g.owner_id
    into v_owner_id
    from public.groups g
    where g.id = p_group_id
    for update;

    if v_owner_id is null or v_owner_id <> auth.uid() then
        raise exception 'Only the current owner can transfer ownership';
    end if;

    if p_new_owner_id = v_owner_id then
        raise exception 'The new owner must be another member';
    end if;

    if not exists (
        select 1
        from public.group_members gm
        where gm.group_id = p_group_id
          and gm.user_id = p_new_owner_id
    ) then
        raise exception 'The new owner must already be a group member';
    end if;

    update public.group_members
    set role = 'admin'
    where group_id = p_group_id
      and user_id = v_owner_id;

    update public.group_members
    set role = 'owner'
    where group_id = p_group_id
      and user_id = p_new_owner_id;

    update public.groups
    set owner_id = p_new_owner_id,
        updated_at = now()
    where id = p_group_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Delete a group. Does not delete user accounts, trips, or documents.
-- ---------------------------------------------------------------------

create or replace function public.delete_group(p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;

    delete from public.groups
    where id = p_group_id
      and owner_id = auth.uid();

    if not found then
        raise exception 'Group not found or permission denied';
    end if;
end;
$$;


-- ---------------------------------------------------------------------
-- Owner-only group editing.
-- ---------------------------------------------------------------------

create or replace function public.update_group_details(
    p_group_id uuid,
    p_name text,
    p_description text default null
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

    if p_name is null or char_length(trim(p_name)) not between 1 and 80 then
        raise exception 'Group name must contain 1 to 80 characters';
    end if;

    if p_description is not null and char_length(p_description) > 500 then
        raise exception 'Description cannot exceed 500 characters';
    end if;

    update public.groups
    set name = trim(p_name),
        description = p_description,
        updated_at = now()
    where id = p_group_id
      and owner_id = auth.uid();

    if not found then
        raise exception 'Group not found or permission denied';
    end if;
end;
$$;

-- ---------------------------------------------------------------------
-- Admin invitation listing. Token hashes are never returned.
-- ---------------------------------------------------------------------

create or replace function public.list_group_invitations(
    p_group_id uuid
)
returns table (
    invitation_id uuid,
    invited_email text,
    invited_by uuid,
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
    if auth.uid() is null
       or not public.is_group_admin(p_group_id) then
        raise exception 'Group administrator permission required';
    end if;

    return query
    select gi.id, gi.invited_email, gi.invited_by,
           gi.status, gi.expires_at, gi.created_at
    from public.group_invitations gi
    where gi.group_id = p_group_id
    order by gi.created_at desc;
end;
$$;

-- ---------------------------------------------------------------------
-- Function permissions: no anonymous or public execution.
-- ---------------------------------------------------------------------

revoke all on function public.create_group(text, text) from public;
revoke all on function public.invite_group_member(uuid, text, text, timestamptz) from public;
revoke all on function public.accept_group_invitation(text) from public;
revoke all on function public.revoke_group_invitation(uuid) from public;
revoke all on function public.remove_group_member(uuid, uuid) from public;
revoke all on function public.set_group_admin(uuid, uuid, boolean) from public;
revoke all on function public.transfer_group_ownership(uuid, uuid) from public;
revoke all on function public.delete_group(uuid) from public;
revoke all on function public.update_group_details(uuid, text, text) from public;
revoke all on function public.list_group_invitations(uuid) from public;

grant execute on function public.create_group(text, text) to authenticated;
grant execute on function public.invite_group_member(uuid, text, text, timestamptz) to authenticated;
grant execute on function public.accept_group_invitation(text) to authenticated;
grant execute on function public.revoke_group_invitation(uuid) to authenticated;
grant execute on function public.remove_group_member(uuid, uuid) to authenticated;
grant execute on function public.set_group_admin(uuid, uuid, boolean) to authenticated;
grant execute on function public.transfer_group_ownership(uuid, uuid) to authenticated;
grant execute on function public.delete_group(uuid) to authenticated;
grant execute on function public.update_group_details(uuid, text, text) to authenticated;
grant execute on function public.list_group_invitations(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------

alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.group_invitations enable row level security;

revoke all on table public.groups from anon, authenticated;
revoke all on table public.group_members from anon, authenticated;
revoke all on table public.group_invitations from anon, authenticated;

grant select on public.groups to authenticated;
grant select on public.group_members to authenticated;

create policy "Group members can view their groups"
on public.groups
for select
to authenticated
using (public.is_group_member(id));

create policy "Group members can view membership"
on public.group_members
for select
to authenticated
using (public.is_group_member(group_id));

-- Invitations intentionally have no direct client read/write policies.
-- All invitation operations go through the restricted functions above.

-- ---------------------------------------------------------------------
-- Deferred database-level owner membership invariant.
-- Every surviving group must have exactly its owner as the sole
-- member with role='owner' at transaction commit.
-- ---------------------------------------------------------------------

create or replace function public.assert_group_owner_invariant(
    p_group_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_owner_id uuid;
begin
    select g.owner_id
    into v_owner_id
    from public.groups g
    where g.id = p_group_id;

    if not found then
        return;
    end if;

    if not exists (
        select 1
        from public.group_members gm
        where gm.group_id = p_group_id
          and gm.user_id = v_owner_id
          and gm.role = 'owner'
    ) or exists (
        select 1
        from public.group_members gm
        where gm.group_id = p_group_id
          and gm.role = 'owner'
          and gm.user_id <> v_owner_id
    ) then
        raise exception 'Group owner membership invariant violated';
    end if;
end;
$$;

create or replace function public.check_group_owner_invariant_trigger()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if tg_table_name = 'groups' then
        perform public.assert_group_owner_invariant(new.id);
    else
        if tg_op <> 'INSERT' then
            perform public.assert_group_owner_invariant(old.group_id);
        end if;

        if tg_op <> 'DELETE' then
            if tg_op = 'INSERT' or new.group_id is distinct from old.group_id then
                perform public.assert_group_owner_invariant(new.group_id);
            end if;
        end if;
    end if;

    return null;
end;
$$;

revoke all on function public.assert_group_owner_invariant(uuid) from public;
revoke all on function public.check_group_owner_invariant_trigger() from public;

create constraint trigger groups_owner_invariant
after insert or update on public.groups
deferrable initially deferred
for each row
execute function public.check_group_owner_invariant_trigger();

create constraint trigger group_members_owner_invariant
after insert or update or delete on public.group_members
deferrable initially deferred
for each row
execute function public.check_group_owner_invariant_trigger();

commit;
