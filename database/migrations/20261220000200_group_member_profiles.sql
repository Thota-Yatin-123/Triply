begin;

create or replace function public.list_group_members(
    p_group_id uuid
)
returns table (
    user_id uuid,
    role text,
    joined_at timestamptz,
    display_name text,
    avatar_url text
)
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
    select
        gm.user_id,
        gm.role,
        gm.joined_at,
        coalesce(
            nullif(trim(u.raw_user_meta_data ->> 'full_name'), ''),
            nullif(
                trim(concat_ws(
                    ' ',
                    u.raw_user_meta_data ->> 'first_name',
                    u.raw_user_meta_data ->> 'last_name'
                )),
                ''
            ),
            'Triply member'
        ),
        coalesce(
            nullif(u.raw_user_meta_data ->> 'avatar_url', ''),
            nullif(u.raw_user_meta_data ->> 'picture', '')
        )
    from public.group_members gm
    join auth.users u on u.id = gm.user_id
    where gm.group_id = p_group_id
    order by
        case gm.role
            when 'owner' then 0
            when 'admin' then 1
            else 2
        end,
        gm.joined_at;
end;
$$;

revoke all on function public.list_group_members(uuid) from public;
grant execute on function public.list_group_members(uuid) to authenticated;

commit;
