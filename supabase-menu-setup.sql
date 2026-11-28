-- Run this once in the Supabase SQL Editor.
-- Only authenticated users explicitly listed in rosto_menu_access can read or edit the shared menu.

grant usage on schema public to authenticated;

create table if not exists public.rosto_menu_access (
  user_id uuid primary key references auth.users(id) on delete cascade
);

alter table public.rosto_menu_access enable row level security;
revoke all on table public.rosto_menu_access from anon, authenticated;
grant select on table public.rosto_menu_access to authenticated;

drop policy if exists "rosto users can check their own access" on public.rosto_menu_access;
create policy "rosto users can check their own access"
  on public.rosto_menu_access
  for select
  to authenticated
  using (user_id = auth.uid());

create table if not exists public.rosto_shared_menu (
  id smallint primary key check (id = 1),
  menu jsonb not null check (jsonb_typeof(menu) = 'array'),
  version bigint not null default 1,
  updated_at timestamptz not null default now(),
  updated_by uuid not null references auth.users(id)
);

alter table public.rosto_shared_menu enable row level security;
revoke all on table public.rosto_shared_menu from anon, authenticated;
grant select, insert, update on table public.rosto_shared_menu to authenticated;

drop policy if exists "rosto approved users can read menu" on public.rosto_shared_menu;
create policy "rosto approved users can read menu"
  on public.rosto_shared_menu
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.rosto_menu_access
      where user_id = auth.uid()
    )
  );

drop policy if exists "rosto approved users can create menu" on public.rosto_shared_menu;
create policy "rosto approved users can create menu"
  on public.rosto_shared_menu
  for insert
  to authenticated
  with check (
    updated_by = auth.uid()
    and exists (
      select 1
      from public.rosto_menu_access
      where user_id = auth.uid()
    )
  );

drop policy if exists "rosto approved users can update menu" on public.rosto_shared_menu;
create policy "rosto approved users can update menu"
  on public.rosto_shared_menu
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.rosto_menu_access
      where user_id = auth.uid()
    )
  )
  with check (
    updated_by = auth.uid()
    and exists (
      select 1
      from public.rosto_menu_access
      where user_id = auth.uid()
    )
  );

-- After creating an Auth user in Supabase, authorize it with:
-- insert into public.rosto_menu_access (user_id)
-- select id from auth.users where email = 'your-login@example.com'
-- on conflict do nothing;
