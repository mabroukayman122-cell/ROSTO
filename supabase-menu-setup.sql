-- Run this once in the Supabase SQL Editor.
-- Only authenticated users explicitly listed in rosto_menu_access can read or edit restaurant data.
-- Create the owner's Auth user in Supabase first, then authorize that user's UUID with the query at the end.
-- The browser app uses only the project's public anon/publishable key; never put service_role keys in the app.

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

create table if not exists public.rosto_shared_data (
  id smallint primary key check (id = 1),
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  version bigint not null default 1,
  updated_at timestamptz not null default now(),
  updated_by uuid not null references auth.users(id)
);

alter table public.rosto_shared_data enable row level security;
revoke all on table public.rosto_shared_data from anon, authenticated;
grant select, insert, update on table public.rosto_shared_data to authenticated;

drop policy if exists "rosto approved users can read shared data" on public.rosto_shared_data;
create policy "rosto approved users can read shared data"
  on public.rosto_shared_data
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.rosto_menu_access
      where user_id = auth.uid()
    )
  );

drop policy if exists "rosto approved users can create shared data" on public.rosto_shared_data;
create policy "rosto approved users can create shared data"
  on public.rosto_shared_data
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

drop policy if exists "rosto approved users can update shared data" on public.rosto_shared_data;
create policy "rosto approved users can update shared data"
  on public.rosto_shared_data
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

create table if not exists public.rosto_invoice_counter (
  id smallint primary key check (id = 1),
  last_no bigint not null default 0
);

alter table public.rosto_invoice_counter enable row level security;
revoke all on table public.rosto_invoice_counter from anon, authenticated;

create or replace function public.rosto_reserve_invoice_no()
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  current_user_id uuid := auth.uid();
  shared_max bigint;
  reserved_no bigint;
begin
  if current_user_id is null or not exists (
    select 1 from public.rosto_menu_access where user_id = current_user_id
  ) then
    raise exception 'not authorized';
  end if;

  select coalesce(max(
    case when jsonb_typeof(item.value -> 'no') = 'number'
      then (item.value ->> 'no')::bigint else 0 end
  ), 0)
  into shared_max
  from public.rosto_shared_data data
  cross join lateral jsonb_array_elements(
    case when jsonb_typeof(data.payload #> '{state,orders}') = 'array'
      then data.payload #> '{state,orders}' else '[]'::jsonb end
  ) as item(value)
  where data.id = 1;

  insert into public.rosto_invoice_counter (id, last_no)
  values (1, greatest(1, shared_max + 1))
  on conflict (id) do update
    set last_no = greatest(rosto_invoice_counter.last_no + 1, excluded.last_no)
  returning last_no into reserved_no;

  return reserved_no;
end;
$$;

revoke all on function public.rosto_reserve_invoice_no() from public, anon, authenticated;
grant execute on function public.rosto_reserve_invoice_no() to authenticated;

-- After creating an Auth user in Supabase, authorize it with:
-- insert into public.rosto_menu_access (user_id)
-- select id from auth.users where email = 'your-login@example.com'
-- on conflict do nothing;
