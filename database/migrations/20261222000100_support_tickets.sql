begin;

create table public.support_tickets (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references auth.users(id) on delete cascade,
    reference text not null unique,
    subject text not null check (char_length(trim(subject)) between 3 and 120),
    category text not null check (
        category in ('account', 'booking', 'payments', 'technical', 'other')
    ),
    description text not null check (
        char_length(trim(description)) between 10 and 5000
    ),
    status text not null default 'open' check (
        status in ('open', 'in_progress', 'waiting_for_user', 'resolved', 'closed')
    ),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index support_tickets_user_created_idx
    on public.support_tickets(user_id, created_at desc);

create table public.support_ticket_messages (
    id uuid primary key default gen_random_uuid(),
    ticket_id uuid not null references public.support_tickets(id) on delete cascade,
    sender_id uuid references auth.users(id) on delete set null,
    sender_type text not null check (sender_type in ('user', 'support')),
    message text not null check (
        char_length(trim(message)) between 1 and 5000
    ),
    created_at timestamptz not null default now()
);

create index support_ticket_messages_ticket_created_idx
    on public.support_ticket_messages(ticket_id, created_at);

alter table public.support_tickets enable row level security;
alter table public.support_ticket_messages enable row level security;

revoke all on public.support_tickets from anon, authenticated;
revoke all on public.support_ticket_messages from anon, authenticated;

grant all on public.support_tickets to service_role;
grant all on public.support_ticket_messages to service_role;

commit;
