-- Lets CRs see whether each notification went out. Run once, after database-3-notifications.sql.

alter table public.push_queue add column phones int, add column delivered int;

-- Same as before, and also says which rows each message came from
create or replace function public.push_take() returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare msgs jsonb;
begin
  delete from public.push_queue where created < now() - interval '7 days';
  with taken as (
    update public.push_queue set sent = now() where sent is null and send_after <= now() returning *
  ), merged as (
    select title, only_endpoint, string_agg(body, E'\n' order by id) as body, min(id) as id, array_agg(id) as ids
    from taken where created > now() - interval '3 hours' group by title, only_endpoint
  )
  select jsonb_agg(jsonb_build_object('ids', ids, 'title', title, 'body', left(body, 600), 'only', only_endpoint) order by id) into msgs from merged;
  return jsonb_build_object(
    'key', (select jsonb_build_object('public', public_key, 'private', private_key) from public.push_keys),
    'messages', coalesce(msgs, '[]'),
    'phones', case when msgs is null then '[]' else
      coalesce((select jsonb_agg(jsonb_build_object('endpoint', endpoint, 'p256dh', p256dh, 'auth', auth)) from public.push_phones), '[]') end);
end $$;

-- The Edge Function reports how many phones' push services accepted a message
create function public.push_done(p_ids bigint[], p_phones int, p_delivered int) returns void
language sql security definer set search_path = ''
as $$ update public.push_queue set phones = p_phones, delivered = p_delivered where id = any (p_ids) $$;

-- What the CR panel shows. Anyone who is not a CR gets nothing.
create function public.push_status() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select case when public.is_cr() then jsonb_build_object(
    'phones', (select count(*) from public.push_phones),
    'last', coalesce((select jsonb_agg(to_jsonb(x) order by x.id desc) from (
      select id, title, body, sent, phones, delivered,
        case when sent is null and created < now() - interval '3 minutes' then 'late'
          when sent is null then 'waiting'
          when delivered is not null then 'sent'
          when sent < now() - interval '3 minutes' then 'failed'
          else 'waiting' end as state
      from public.push_queue where only_endpoint is null order by id desc limit 5) x), '[]')) end
$$;

revoke execute on function public.push_done(bigint[], int, int), public.push_status() from public, anon, authenticated;
grant execute on function public.push_done(bigint[], int, int) to service_role;
grant execute on function public.push_status() to authenticated;
