-- Phone notifications. Run once, after setup.sql.
-- Saving a change puts a message in push_queue. Every minute the database asks the
-- Edge Function "push" to send what is waiting to every phone in push_phones.

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- 1. Phones that turned notifications on. No names or emails.
create table public.push_phones (
  endpoint text primary key check (char_length(endpoint) < 1000 and endpoint ~
    '^https://(fcm\.googleapis\.com|([a-z0-9-]+\.)*push\.services\.mozilla\.com|([a-z0-9-]+\.)*push\.apple\.com|([a-z0-9-]+\.)*notify\.windows\.com)/'),
  p256dh text not null check (p256dh ~ '^[A-Za-z0-9_-]{87}$'),
  auth text not null check (auth ~ '^[A-Za-z0-9_-]{22}$'),
  added timestamptz not null default now()
);

-- 2. Messages waiting to go out, and those already sent
create table public.push_queue (
  id bigint generated always as identity primary key,
  source text not null,          -- what the message is about
  kind text not null,            -- new, moved, off, cancel, back, update, remind, hello
  was text,                      -- the old time, for "moved"
  title text not null,
  body text not null,
  only_endpoint text,            -- set when the message is for one phone
  created timestamptz not null default now(),
  send_after timestamptz not null default now() + interval '20 seconds',
  sent timestamptz
);

-- 3. The site's own signing key. The Edge Function makes it the first time it runs.
create table public.push_keys (
  id int primary key default 1 check (id = 1),
  public_key text not null,
  private_key jsonb not null
);

-- Nobody can open these tables from the website
alter table public.push_phones enable row level security;
alter table public.push_queue enable row level security;
alter table public.push_keys enable row level security;
revoke all on public.push_phones, public.push_queue, public.push_keys from public, anon, authenticated;

-- ---------- What the website may do ----------
create function public.push_public_key() returns text
language sql stable security definer set search_path = ''
as $$ select public_key from public.push_keys $$;

create function public.push_on(p_endpoint text, p_key text, p_auth text) returns void
language plpgsql security definer set search_path = ''
as $$
declare is_new boolean;
begin
  if (select count(*) from public.push_phones) >= 1000 then raise exception 'list is full'; end if;
  insert into public.push_phones (endpoint, p256dh, auth) values (p_endpoint, p_key, p_auth)
    on conflict (endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth
    returning xmax = 0 into is_new;
  if is_new then
    insert into public.push_queue (source, kind, title, body, only_endpoint, send_after)
    values ('hello', 'hello', 'Notifications are on', 'You will hear about cancelled classes, new CTs and CR updates here.', p_endpoint, now());
  end if;
end $$;

create function public.push_off(p_endpoint text) returns void
language sql security definer set search_path = ''
as $$ delete from public.push_phones where endpoint = p_endpoint $$;

-- ---------- What only the Edge Function may do ----------
create function public.push_set_key(p_public text, p_private jsonb) returns void
language sql security definer set search_path = ''
as $$ insert into public.push_keys (public_key, private_key) values (p_public, p_private) on conflict do nothing $$;

-- Hands over the waiting messages once. Same title = one notification.
create function public.push_take() returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare msgs jsonb;
begin
  delete from public.push_queue where created < now() - interval '7 days';
  with taken as (
    update public.push_queue set sent = now() where sent is null and send_after <= now() returning *
  ), merged as (
    select title, only_endpoint, string_agg(body, E'\n' order by id) as body, min(id) as id
    from taken where created > now() - interval '3 hours' group by title, only_endpoint
  )
  select jsonb_agg(jsonb_build_object('title', title, 'body', left(body, 600), 'only', only_endpoint) order by id) into msgs from merged;
  return jsonb_build_object(
    'key', (select jsonb_build_object('public', public_key, 'private', private_key) from public.push_keys),
    'messages', coalesce(msgs, '[]'),
    'phones', case when msgs is null then '[]' else
      coalesce((select jsonb_agg(jsonb_build_object('endpoint', endpoint, 'p256dh', p256dh, 'auth', auth)) from public.push_phones), '[]') end);
end $$;

-- Forgets phones that turned notifications off or removed the browser
create function public.push_gone(p_endpoints text[]) returns void
language sql security definer set search_path = ''
as $$ delete from public.push_phones where endpoint = any (p_endpoints) $$;

-- ---------- Wording ----------
create function public.push_day(d date) returns text
language sql stable set search_path = ''
as $$ select case d - (now() at time zone 'Asia/Dhaka')::date when 0 then 'today' when 1 then 'tomorrow' else to_char(d, 'Dy, FMDD Mon') end $$;

create function public.push_when(t timestamp) returns text
language sql stable set search_path = ''
as $$ select replace(replace(public.push_day(t::date), 'today', 'Today'), 'tomorrow', 'Tomorrow') || ', ' || to_char(t, 'FMHH12:MI AM') $$;

create function public.push_ct_name(c public.cts) returns text
language sql immutable set search_path = ''
as $$ select c.course || ' ' || case when c.type = 'CT' then 'CT ' || coalesce(c.no::text, '') else lower(c.type) end $$;

-- ---------- CT, lab test, viva or project added, moved or deleted ----------
create function public.push_ct() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  c public.cts;
  src text;
  local_now timestamp := now() at time zone 'Asia/Dhaka';
begin
  if tg_op = 'DELETE' then c := old; else c := new; end if;
  if c.term <> (select term from public.settings where id = 1) then return null; end if;
  src := 'ct ' || c.term || ' ' || public.push_ct_name(c);

  if tg_op = 'INSERT' then
    -- Undo after a delete: nothing really changed
    delete from public.push_queue where source = src and kind = 'off' and sent is null and was = c.at;
    if found or c.at::timestamp <= local_now then return null; end if;
    insert into public.push_queue (source, kind, title, body)
    values (src, 'new', 'New: ' || public.push_ct_name(c), public.push_when(c.at::timestamp) || E'\n' || left(c.syllabus, 200));

  elsif tg_op = 'UPDATE' then
    -- Not sent yet: just correct the waiting message
    update public.push_queue set source = src, title = 'New: ' || public.push_ct_name(c),
      body = public.push_when(c.at::timestamp) || E'\n' || left(c.syllabus, 200)
      where source = 'ct ' || old.term || ' ' || public.push_ct_name(old) and kind = 'new' and sent is null;
    if found or old.at = new.at then return null; end if;
    delete from public.push_queue where source = src and kind = 'moved' and sent is null and was = c.at;
    if found or c.at::timestamp <= local_now then return null; end if;
    update public.push_queue set body = 'Now ' || public.push_when(c.at::timestamp) where source = src and kind = 'moved' and sent is null;
    if found then return null; end if;
    insert into public.push_queue (source, kind, was, title, body)
    values (src, 'moved', old.at, public.push_ct_name(c) || ' has a new time', 'Now ' || public.push_when(c.at::timestamp));

  else
    delete from public.push_queue where source = src and kind = 'new' and sent is null;
    if found or c.at::timestamp <= local_now then return null; end if;
    delete from public.push_queue where source = src and kind = 'moved' and sent is null;
    insert into public.push_queue (source, kind, was, title, body)
    values (src, 'off', c.at, public.push_ct_name(c) || ' is off', 'It was set for ' || public.push_when(c.at::timestamp));
  end if;
  return null;
exception when others then
  raise warning 'push_ct: %', sqlerrm;   -- a notification problem must never stop a CR from saving
  return null;
end $$;
create trigger push_ct after insert or update or delete on public.cts for each row execute function public.push_ct();

-- ---------- Class cancelled, or back on ----------
create function public.push_cancel() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  c public.cancelled;
  src text;
  line text;
  twin boolean;
  back boolean := tg_op = 'DELETE';
begin
  if back then c := old; else c := new; end if;
  if c.term <> (select term from public.settings where id = 1)
    or c.date + c.time::time <= (now() at time zone 'Asia/Dhaka') then return null; end if;
  src := concat_ws(' ', 'class', c.term, c.date, c.time, c.course, c.class_group);
  -- The cancel form saves a new copy of a class first and then removes the old copy
  twin := exists (select 1 from public.cancelled x where x.id <> c.id and x.term = c.term and x.date = c.date
    and x.time = c.time and x.course = c.course and x.class_group = c.class_group);
  if twin and back then return null; end if;
  line := case when c.course = 'CT' then 'CT slot'
      when c.class_group = '' then c.course || ' class'
      else c.course || ' lab (' || replace(c.class_group, 'All', 'A1 and A2') || ')' end
    || ', ' || to_char(c.time::time, 'FMHH12:MI AM')
    || case when back or c.reason = '' then '' else ' · ' || left(c.reason, 150) end;
  if twin then   -- already cancelled: only correct a message that has not gone out
    update public.push_queue set body = line where source = src and kind = 'cancel' and sent is null;
    return null;
  end if;
  -- Undo: the opposite message has not gone out yet, so drop both
  delete from public.push_queue where source = src and kind = case when back then 'cancel' else 'back' end and sent is null;
  if found then return null; end if;
  insert into public.push_queue (source, kind, title, body)
  values (src, case when back then 'back' else 'cancel' end,
    case when back then 'Back on ' else 'Cancelled ' end
      || case when not back and c.date > (now() at time zone 'Asia/Dhaka')::date + 1 then 'on ' else '' end
      || public.push_day(c.date), line);
  return null;
exception when others then
  raise warning 'push_cancel: %', sqlerrm;
  return null;
end $$;
create trigger push_cancel after insert or delete on public.cancelled for each row execute function public.push_cancel();

-- ---------- A CR's own words ----------
create function public.push_update() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    delete from public.push_queue where source = 'update ' || old.text and sent is null;
  elsif tg_op = 'UPDATE' then
    -- Fixing a typo after it was sent does not send it again
    update public.push_queue set source = 'update ' || new.text, body = new.text where source = 'update ' || old.text and sent is null;
  elsif new.term = (select term from public.settings where id = 1)
    and not exists (select 1 from public.push_queue where source = 'update ' || new.text and created > now() - interval '1 hour') then
    insert into public.push_queue (source, kind, title, body) values ('update ' || new.text, 'update', 'Update from the CR', new.text);
  end if;
  return null;
exception when others then
  raise warning 'push_update: %', sqlerrm;
  return null;
end $$;
create trigger push_update after insert or update or delete on public.updates for each row execute function public.push_update();

-- ---------- The night before ----------
create function public.push_remind() returns void
language sql security definer set search_path = ''
as $$
  insert into public.push_queue (source, kind, title, body, send_after)
  select 'remind', 'remind',
    'Tomorrow: ' || string_agg(public.push_ct_name(c), ', ' order by (c).at),
    string_agg(case when n > 1 then public.push_ct_name(c) || ', ' else '' end || to_char((c).at::timestamp, 'FMHH12:MI AM') || ' · ' || left((c).syllabus, 150), E'\n' order by (c).at),
    now()
  from (select x, count(*) over () as n from public.cts x
    where x.term = (select term from public.settings where id = 1)
      and left(x.at, 10) = to_char((now() at time zone 'Asia/Dhaka')::date + 1, 'YYYY-MM-DD')) as q(c, n)
  having count(*) > 0
$$;

-- ---------- Who may call what ----------
revoke execute on function public.push_public_key(), public.push_on(text, text, text), public.push_off(text),
  public.push_set_key(text, jsonb), public.push_take(), public.push_gone(text[]), public.push_remind(),
  public.push_day(date), public.push_when(timestamp), public.push_ct_name(public.cts),
  public.push_ct(), public.push_cancel(), public.push_update() from public, anon, authenticated;
grant execute on function public.push_public_key(), public.push_on(text, text, text), public.push_off(text) to anon, authenticated;
grant execute on function public.push_set_key(text, jsonb), public.push_take(), public.push_gone(text[]) to service_role;

-- ---------- Timers (times are UTC: 14:00 is 8:00 PM in Dhaka) ----------
select cron.schedule('push-send', '* * * * *', $$
  select net.http_post(url := 'https://dmdwaoiiwnncfvgomnib.supabase.co/functions/v1/push', body := '{}'::jsonb, timeout_milliseconds := 20000)
  where exists (select 1 from public.push_queue where sent is null and send_after <= now())
$$);
select cron.schedule('push-remind', '0 14 * * *', 'select public.push_remind()');
