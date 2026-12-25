-- CRs are now recognised by Gmail address
drop table public.crs;
create table public.crs (
  email text primary key check (email = lower(email)),
  name text not null check (char_length(name) between 1 and 40),
  is_admin boolean not null default false
);

create function public.my_email() returns text
language sql stable set search_path = ''
as $$ select case when auth.jwt() -> 'app_metadata' ->> 'provider' = 'google' then lower(auth.jwt() ->> 'email') end $$;

create or replace function public.is_cr() returns boolean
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

insert into public.crs (email, name, is_admin) values ('nahiarabir@gmail.com', 'Nahiar', true);

-- Level 2, Term 1: the January 2026 routine, written as hour|course|room|group|teacher
insert into public.routine (term, weekday, slots)
select '2-1', d, (select jsonb_agg(jsonb_build_object('time', split_part(x,'|',1)||':00', 'course', split_part(x,'|',2), 'room', split_part(x,'|',3), 'group', split_part(x,'|',4), 'teacher', split_part(x,'|',5)) order by n)
  from unnest(string_to_array(replace(t,'@','ECE-1104'), ';')) with ordinality u(x, n))
from (values
(6,'08|CT|@;09|Math 213|@||ODE: Jasim Sir;10|CSE 281|@;11|BME 203|@'),
(0,'08|BME 201|@;09|Math 213|@||Farid Sir;10|EEE 273|@;11|CSE 282|405|A1;14|BME 202||All'),
(1,'09|EEE 273|@;10|CSE 281|@;11|EEE 274|B-24|A1;11|CSE 282|405|A2'),
(2,'08|Math 213|@||Farid Sir;09|BME 201|@;10|CSE 281|@;11|BME 203|@;12|BME 201|@;14|BME 204||A2'),
(3,'08|CT|@;09|EEE 273|@;10|BME 203|@;11|BME 204||A1;11|EEE 274|B-24|A2')
) v(d, t);
