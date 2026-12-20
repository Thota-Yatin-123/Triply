begin;

create table public.member_private_profiles (
    user_id uuid primary key references auth.users(id) on delete cascade,
    date_of_birth date,
    blood_group text check (
        blood_group is null or blood_group in (
            'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Unknown'
        )
    ),
    allergies text[] not null default '{}',
    medical_notes text,
    emergency_contacts jsonb not null default '[]'::jsonb
        check (jsonb_typeof(emergency_contacts) = 'array'),
    identity_documents jsonb not null default '[]'::jsonb
        check (jsonb_typeof(identity_documents) = 'array'),
    updated_at timestamptz not null default now(),
    constraint medical_notes_length check (
        medical_notes is null or length(medical_notes) <= 4000
    )
);

create table public.group_member_profile_shares (
    group_id uuid not null,
    member_user_id uuid not null,
    field_key text not null check (field_key in (
        'date_of_birth',
        'blood_group',
        'allergies',
        'medical_notes',
        'emergency_contacts',
        'identity_documents'
    )),
    shared_at timestamptz not null default now(),
    primary key (group_id, member_user_id, field_key),
    foreign key (group_id, member_user_id)
        references public.group_members(group_id, user_id)
        on delete cascade
);

alter table public.member_private_profiles enable row level security;
alter table public.group_member_profile_shares enable row level security;

revoke all on public.member_private_profiles from anon, authenticated;
revoke all on public.group_member_profile_shares from anon, authenticated;

create or replace function public.get_my_private_profile()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_profile jsonb;
begin
    if auth.uid() is null then
        raise exception 'Authentication required';
    end if;

    select jsonb_build_object(
        'date_of_birth', p.date_of_birth,
        'blood_group', p.blood_group,
        'allergies', p.allergies,
        'medical_notes', p.medical_notes,
        'emergency_contacts', p.emergency_contacts,
        'identity_documents', p.identity_documents,
        'updated_at', p.updated_at
    )
    into v_profile
    from public.member_private_profiles p
    where p.user_id = auth.uid();

    return coalesce(v_profile, '{}'::jsonb);
end;
$$;

create or replace function public.save_my_private_profile(
    p_date_of_birth date default null,
    p_blood_group text default null,
    p_allergies text[] default '{}',
    p_medical_notes text default null,
    p_emergency_contacts jsonb default '[]'::jsonb,
    p_identity_documents jsonb default '[]'::jsonb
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

    if p_blood_group is not null and p_blood_group not in (
        'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Unknown'
    ) then
        raise exception 'Invalid blood group';
    end if;

    if p_emergency_contacts is null
       or jsonb_typeof(p_emergency_contacts) <> 'array'
       or p_identity_documents is null
       or jsonb_typeof(p_identity_documents) <> 'array'
       or length(coalesce(p_medical_notes, '')) > 4000 then
        raise exception 'Invalid profile data';
    end if;

    insert into public.member_private_profiles (
        user_id, date_of_birth, blood_group, allergies,
        medical_notes, emergency_contacts, identity_documents, updated_at
    )
    values (
        auth.uid(), p_date_of_birth, p_blood_group,
        coalesce(p_allergies, '{}'), p_medical_notes,
        p_emergency_contacts, p_identity_documents, now()
    )
    on conflict (user_id) do update set
        date_of_birth = excluded.date_of_birth,
        blood_group = excluded.blood_group,
        allergies = excluded.allergies,
        medical_notes = excluded.medical_notes,
        emergency_contacts = excluded.emergency_contacts,
        identity_documents = excluded.identity_documents,
        updated_at = now();
end;
$$;

create or replace function public.set_my_group_profile_sharing(
    p_group_id uuid,
    p_field_key text,
    p_shared boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    if auth.uid() is null
       or not public.is_group_member(p_group_id) then
        raise exception 'Group membership required';
    end if;

    if p_field_key not in (
        'date_of_birth', 'blood_group', 'allergies',
        'medical_notes', 'emergency_contacts', 'identity_documents'
    ) then
        raise exception 'Invalid profile field';
    end if;

    if p_shared then
        insert into public.group_member_profile_shares (
            group_id, member_user_id, field_key
        )
        values (p_group_id, auth.uid(), p_field_key)
        on conflict do nothing;
    else
        delete from public.group_member_profile_shares
        where group_id = p_group_id
          and member_user_id = auth.uid()
          and field_key = p_field_key;
    end if;
end;
$$;

create or replace function public.get_group_member_profiles(
    p_group_id uuid
)
returns table (
    user_id uuid,
    profile_data jsonb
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
        jsonb_strip_nulls(jsonb_build_object(
            'date_of_birth', case when exists (
                select 1 from public.group_member_profile_shares s
                where s.group_id = p_group_id
                  and s.member_user_id = gm.user_id
                  and s.field_key = 'date_of_birth'
            ) then to_jsonb(p.date_of_birth) end,
            'blood_group', case when exists (
                select 1 from public.group_member_profile_shares s
                where s.group_id = p_group_id
                  and s.member_user_id = gm.user_id
                  and s.field_key = 'blood_group'
            ) then to_jsonb(p.blood_group) end,
            'allergies', case when exists (
                select 1 from public.group_member_profile_shares s
                where s.group_id = p_group_id
                  and s.member_user_id = gm.user_id
                  and s.field_key = 'allergies'
            ) then to_jsonb(p.allergies) end,
            'medical_notes', case when exists (
                select 1 from public.group_member_profile_shares s
                where s.group_id = p_group_id
                  and s.member_user_id = gm.user_id
                  and s.field_key = 'medical_notes'
            ) then to_jsonb(p.medical_notes) end,
            'emergency_contacts', case when exists (
                select 1 from public.group_member_profile_shares s
                where s.group_id = p_group_id
                  and s.member_user_id = gm.user_id
                  and s.field_key = 'emergency_contacts'
            ) then p.emergency_contacts end,
            'identity_documents', case when exists (
                select 1 from public.group_member_profile_shares s
                where s.group_id = p_group_id
                  and s.member_user_id = gm.user_id
                  and s.field_key = 'identity_documents'
            ) then p.identity_documents end
        ))
    from public.group_members gm
    left join public.member_private_profiles p
        on p.user_id = gm.user_id
    where gm.group_id = p_group_id;
end;
$$;

revoke all on function public.get_my_private_profile() from public;
revoke all on function public.save_my_private_profile(date, text, text[], text, jsonb, jsonb) from public;
revoke all on function public.set_my_group_profile_sharing(uuid, text, boolean) from public;
revoke all on function public.get_group_member_profiles(uuid) from public;

grant execute on function public.get_my_private_profile() to authenticated;
grant execute on function public.save_my_private_profile(date, text, text[], text, jsonb, jsonb) to authenticated;
grant execute on function public.set_my_group_profile_sharing(uuid, text, boolean) to authenticated;
grant execute on function public.get_group_member_profiles(uuid) to authenticated;

commit;
