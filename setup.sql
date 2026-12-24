-- CT and Routine: builds the whole database from nothing.
-- Run it ONLY in a new, empty Supabase project. On the live project it stops with "already exists".
-- Before running, change the Gmail and name in the last line. That person becomes the admin.

-- 1. Who is a CR, by Gmail address
create table public.crs (
  email text primary key check (email = lower(email)),
  name text not null check (char_length(name) between 1 and 40),
  is_admin boolean not null default false
);

-- 2. Which term the class is in (always one row)
create table public.settings (
  id int primary key default 1 check (id = 1),
  term text not null default '2-2'
);
insert into public.settings (id) values (1);

-- 3. CTs, lab tests, vivas and projects
create table public.cts (
  id bigint generated always as identity primary key,
  term text not null,
  type text not null default 'CT',
  course text not null,
  no int,
  at text not null,
  syllabus text not null,
  edited_by text
);

-- 4. Weekly routine: one row per day, 0 = Sunday ... 6 = Saturday
create table public.routine (
  term text not null,
  weekday int not null check (weekday between 0 and 6),
  slots jsonb,
  primary key (term, weekday)
);

-- 5. Changes for one date only (slots is null when there is no class)
create table public.one_day (
  term text not null,
  date date not null,
  slots jsonb,
  primary key (term, date)
);

-- 6. Cancelled classes and labs
create table public.cancelled (
  id bigint generated always as identity primary key,
  term text not null,
  date date not null,
  time text not null,
  course text not null,
  class_group text not null default '',
  teacher text not null default '',
  reason text not null default '',
  edited_by text
);

-- 7. Updates a CR writes in their own words
create table public.updates (
  id bigint generated always as identity primary key,
  term text not null,
  text text not null check (char_length(text) <= 200),
  until date not null,
  edited_by text
);

-- Who is signed in, and are they a CR or the admin?
create function public.my_email() returns text
language sql stable set search_path = ''
as $$ select case when auth.jwt() -> 'app_metadata' ->> 'provider' = 'google' then lower(auth.jwt() ->> 'email') end $$;

create function public.is_cr() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.crs where email = public.my_email()) $$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.crs where email = public.my_email() and is_admin) $$;

-- You see your own row. The admin sees everyone, adds CRs and removes CRs.
alter table public.crs enable row level security;
revoke all on public.crs from anon, authenticated;
grant select, insert, delete on public.crs to authenticated;
create policy "read own row or admin" on public.crs for select to authenticated
  using (email = public.my_email() or public.is_admin());
create policy "admin adds CRs" on public.crs for insert to authenticated
  with check (public.is_admin() and not is_admin);
create policy "admin removes CRs" on public.crs for delete to authenticated
  using (public.is_admin() and not is_admin);

-- Everyone can read the rest. Only CRs can change it.
do $$
declare t text;
begin
  foreach t in array array['settings','cts','routine','one_day','cancelled','updates'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('grant insert, update, delete on public.%I to authenticated', t);
    execute format('create policy "everyone can read" on public.%I for select to anon, authenticated using (true)', t);
    execute format('create policy "only CRs can add" on public.%I for insert to authenticated with check (public.is_cr())', t);
    execute format('create policy "only CRs can edit" on public.%I for update to authenticated using (public.is_cr()) with check (public.is_cr())', t);
    execute format('create policy "only CRs can delete" on public.%I for delete to authenticated using (public.is_cr())', t);
  end loop;
end $$;

-- The database itself writes who made each change
create function public.set_editor() returns trigger
language plpgsql security definer set search_path = ''
as $$ begin
  new.edited_by := (select name from public.crs where email = public.my_email());
  return new;
end $$;
create trigger set_editor before insert or update on public.cts for each row execute function public.set_editor();
create trigger set_editor before insert or update on public.cancelled for each row execute function public.set_editor();
create trigger set_editor before insert or update on public.updates for each row execute function public.set_editor();

-- The first admin
insert into public.crs (email, name, is_admin) values ('your-gmail@gmail.com', 'Your name', true);
