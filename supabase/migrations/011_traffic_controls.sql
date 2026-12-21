-- CampusVerse CAS — 011: TRAFFIC & CONTROLS (run ONCE in Supabase -> SQL Editor, after 000 and 010).
-- Safe to run again. Adds:
--   1) emergency switches (downloads / music / WhatsApp) stored in site_settings under key 'controls'
--      - the DOWNLOADS switch is enforced by the database itself (storage policy), not just by the website
--   2) a small traffic log (what the site serves: downloads, views, song plays)
--   3) admin_traffic_stats(): one call that gives the Admin panel storage, database size and traffic numbers
--   4) optional auto-pause: switch downloads off by itself if there is a sudden surge

-- 1) SWITCH HELPER -----------------------------------------------------------
create or replace function public.site_control(k text, dflt boolean default true)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((select (value ->> k)::boolean from public.site_settings where key = 'controls'), dflt);
$$;
grant execute on function public.site_control(text, boolean) to anon, authenticated;

-- Default switches (everything ON). Does not overwrite an existing row.
insert into public.site_settings (key, value)
values ('controls', jsonb_build_object(
  'downloads', true, 'music', true, 'share', true, 'music_lazy', true,
  'auto_pause', false, 'auto_pause_count', 300,
  'limit_storage_gb', 1, 'limit_bandwidth_gb', 5, 'limit_db_mb', 500,
  'message', 'Downloads are paused for a short while because of heavy traffic. Please try again in a few minutes.'))
on conflict (key) do nothing;

-- Visitors can only get a file link while the DOWNLOADS switch is on.
-- (Administrators are not affected: they have their own policy below.)
drop policy if exists "public read published resource files" on storage.objects;
create policy "public read published resource files" on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'campus-resources'
    and public.site_control('downloads', true)
    and exists (select 1 from public.resources r where r.storage_path = objects.name and r.status = 'published')
  );
drop policy if exists "admins read campus resources" on storage.objects;
create policy "admins read campus resources" on storage.objects
  for select to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin());

-- 2) TRAFFIC LOG -------------------------------------------------------------
create table if not exists public.traffic_events (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('download', 'view', 'music')),
  ref text,
  bytes bigint not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists traffic_events_created_idx on public.traffic_events (created_at desc);
alter table public.traffic_events enable row level security;
revoke all on public.traffic_events from anon, authenticated;   -- only the functions below touch it

-- The website calls this when a file is opened/downloaded or a song starts.
-- Sizes are read from storage by the database, so a visitor cannot send fake numbers.
create or replace function public.log_traffic(p_kind text, p_ref text)
returns void
language plpgsql security definer
set search_path = public, storage
as $$
declare
  v_bytes bigint;
  v_cfg jsonb;
  v_recent int;
begin
  if p_kind not in ('download', 'view', 'music') or p_ref is null or length(p_ref) > 500 then return; end if;

  if p_kind = 'music' then
    select (o.metadata ->> 'size')::bigint into v_bytes
      from storage.objects o where o.bucket_id = 'campus-media' and o.name = p_ref limit 1;
  else
    begin
      select (o.metadata ->> 'size')::bigint into v_bytes
        from public.resources r
        join storage.objects o on o.bucket_id = 'campus-resources' and o.name = r.storage_path
        where r.id = p_ref::uuid and r.status = 'published' limit 1;
    exception when others then
      return;
    end;
  end if;
  if v_bytes is null then return; end if;   -- unknown file: ignore

  insert into public.traffic_events (kind, ref, bytes) values (p_kind, p_ref, v_bytes);

  if random() < 0.01 then
    delete from public.traffic_events where created_at < now() - interval '95 days';
  end if;

  -- optional auto-pause on a sudden surge of file downloads/views
  if p_kind in ('download', 'view') then
    select value into v_cfg from public.site_settings where key = 'controls';
    if coalesce((v_cfg ->> 'auto_pause')::boolean, false) and coalesce((v_cfg ->> 'downloads')::boolean, true) then
      select count(*) into v_recent from public.traffic_events
        where kind in ('download', 'view') and created_at > now() - interval '10 minutes';
      if v_recent >= coalesce((v_cfg ->> 'auto_pause_count')::int, 300) then
        update public.site_settings
           set value = value || jsonb_build_object('downloads', false, 'auto_paused_at', now()),
               updated_at = now()
         where key = 'controls';
      end if;
    end if;
  end if;
end;
$$;
revoke all on function public.log_traffic(text, text) from public;
grant execute on function public.log_traffic(text, text) to anon, authenticated;

-- 3) NUMBERS FOR THE ADMIN PANEL ----------------------------------------------
create or replace function public.admin_traffic_stats()
returns jsonb
language plpgsql security definer
set search_path = public, storage
as $$
declare
  r jsonb;
begin
  if not public.is_admin() then raise exception 'Administrators only'; end if;

  select jsonb_build_object(
    'now', now(),
    'database_bytes', pg_database_size(current_database()),
    'storage', coalesce((
      select jsonb_object_agg(bucket_id, jsonb_build_object('bytes', b, 'files', n))
      from (select bucket_id, coalesce(sum((metadata ->> 'size')::bigint), 0) b, count(*) n
            from storage.objects group by bucket_id) s), '{}'::jsonb),
    'windows', (
      with w(name, span) as (values
        ('m10', interval '10 minutes'), ('h1', interval '1 hour'), ('h24', interval '24 hours'),
        ('d7', interval '7 days'), ('d30', interval '30 days'))
      select jsonb_object_agg(w.name, jsonb_build_object(
        'files',       (select count(*) from public.traffic_events e where e.kind in ('download', 'view') and e.created_at > now() - w.span),
        'downloads',   (select count(*) from public.traffic_events e where e.kind = 'download' and e.created_at > now() - w.span),
        'file_bytes',  (select coalesce(sum(e.bytes), 0) from public.traffic_events e where e.kind in ('download', 'view') and e.created_at > now() - w.span),
        'music',       (select count(*) from public.traffic_events e where e.kind = 'music' and e.created_at > now() - w.span),
        'music_bytes', (select coalesce(sum(e.bytes), 0) from public.traffic_events e where e.kind = 'music' and e.created_at > now() - w.span)))
      from w),
    'hourly', coalesce((
      select jsonb_agg(jsonb_build_object('t', g.h, 'files', coalesce(a.f, 0), 'music', coalesce(a.m, 0), 'bytes', coalesce(a.b, 0)) order by g.h)
      from generate_series(date_trunc('hour', now()) - interval '23 hours', date_trunc('hour', now()), interval '1 hour') g(h)
      left join (
        select date_trunc('hour', created_at) h,
               count(*) filter (where kind in ('download', 'view')) f,
               count(*) filter (where kind = 'music') m,
               sum(bytes) b
        from public.traffic_events
        where created_at >= date_trunc('hour', now()) - interval '23 hours'
        group by 1) a on a.h = g.h), '[]'::jsonb),
    'top', coalesce((
      select jsonb_agg(t.x order by t.b desc)
      from (select jsonb_build_object('kind', e.kind, 'title', coalesce(rs.title, regexp_replace(e.ref, '^.*/', '')), 'hits', count(*), 'bytes', sum(e.bytes)) x,
                   sum(e.bytes) b
            from public.traffic_events e
            left join public.resources rs on e.kind <> 'music' and rs.id::text = e.ref
            where e.created_at > now() - interval '24 hours'
            group by e.kind, e.ref, rs.title
            order by sum(e.bytes) desc limit 8) t), '[]'::jsonb)
  ) into r;
  return r;
end;
$$;
revoke all on function public.admin_traffic_stats() from public, anon;
grant execute on function public.admin_traffic_stats() to authenticated;

-- make the API pick up the changes immediately
notify pgrst, 'reload schema';
