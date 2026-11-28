create table public.capture_shares (
    id uuid primary key,
    owner_id uuid not null references auth.users(id) on delete cascade,
    media_type text not null check (media_type in ('image/png', 'video/quicktime')),
    created_at timestamptz not null default now()
);

alter table public.capture_shares enable row level security;
revoke all on table public.capture_shares from anon, authenticated;
grant select, insert, delete on table public.capture_shares to service_role;
